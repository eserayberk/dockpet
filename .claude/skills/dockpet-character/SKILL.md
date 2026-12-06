---
name: dockpet-character
description: Create a new DockPet character, or redraw/rework an existing character's look, by handing only the drawing to a tool-less artist (the dockpet-character-artist subagent or a local LLM through an OpenAI-compatible server) while you do the concept, integration into the character's folder, build, --render previews, art bible audit, feedback rounds and the PR. Use it whenever the user wants a new DockPet character, pet or karakter ("yeni karakter ekle", "yeni bir pet yapalım", "kaktüs karakteri istiyorum", "add a robot character"), wants to redraw, restyle or change how a character looks ("Eduardo'yu yeniden çiz", "Fındık'ın görünüşünü değiştir", "karakterin çizimini düzelt", "redraw the fox"), or wants Ollama, LM Studio, llama.cpp or vLLM to draw one, even if they don't mention a skill or an artist.
---

# DockPet character workflow

A DockPet character is one folder, `Sources/Characters/<Case>/`, with two files: `<Case>Art.swift` (the drawing, its
`HandPal` and `CharFX` anchors) and `<Case>.swift` (its `CharacterDef`: names, measured numbers, quirks, visit moves,
previews). Weaker models (and local LLMs) draw well from a focused brief, but get lost if they have to navigate the
repo. So the work is split:

- **The artist** writes only drawing code. It never sees the repo, never builds, never touches files. Everything it
  knows comes from one self-contained brief plus your feedback.
- **You** do everything else: the concept, the brief, integration, `./build.sh`, `--render` previews, the art bible
  audit, measurable feedback, and the PR.

Keep that split even when fixing things yourself would be faster: the brief and your feedback are what make the result
reproducible with a local model, and they are what the team is testing.

Rules from `AGENTS.md` that apply all the way through:
- Never create or push `v*` tags, never run `gh release …`, never change version numbers. A PR is not a release request.
- Never run `./build.sh install`: it kills and relaunches the user's running DockPet. Plain `./build.sh` only builds.
- A character PR needs the full art bible audit (step 9). If any item fails, don't open the PR.

Scripts live in `.claude/skills/dockpet-character/scripts/` (Python 3 standard library only). Keep the working files in
`.claude/character-work/<case>/` (git-ignored): `concept.md`, `brief.md`, `reply-N.md`, `feedback-N.md`, `blocks-N/`, `previews-N/`.

## 1. Concept

Agree on the character with the user before anything is drawn; a vague concept produces a vague drawing and wastes
rounds. Ask only for what the user hasn't given, propose the rest and confirm. Read `docs/art-bible.md` §2-§3 and §9 first
so your proposals already fit the rules (size, clickable object, quirks).

Write `concept.md` like this (the `case:` line is required; `build_brief.py` reads it):

```markdown
case: dikenli                 # CharKind case: lowercase ASCII (a-z, 0-9), used everywhere in code; scripts/new-character.sh checks it
name: Dikenli                 # display name (Turkish UI)
rework: no                    # yes = redraw an existing character; then add a "Current code" section (below)
identity: one line: what it is and what makes it recognisable at 32 pt
brain (clickable object): what it is, where it sits, roughly 320 x 140 units (art bible §3: >= 300 x 120, own colour)
palette: roles, not just colours: main (saturated mid tone), shade, accents, clickable object, glow (saturated)
body: legs or a lower body that splits in two, arm length, height ~700 with the object, special parts
personality: two or three traits for the chat persona (§10 format)
quirks: three idle quirks, each 2.5-8 s, with key moments in %, the parts that move and any extra object (§9)
visits: two special visit actions: what the guest does, the host's mark and reaction, a fallback (wave/heart/dance/fist)
```

For a rework, paste the character's current drawing code (its whole `Sources/Characters/<Case>/<Case>Art.swift`:
shape enums, helpers and `drawX`) under a `Current code` heading, and list what must change and what must stay. Helpers
the `<Case>.swift` file calls (quirk paths like `zombieChaseFlyPos`, `BidikEggs`) must stay, or the build tells you.

## 2. Brief

```bash
python3 .claude/skills/dockpet-character/scripts/build_brief.py \
  --concept .claude/character-work/<case>/concept.md --out .claude/character-work/<case>/brief.md
```

The brief is the art bible verbatim, an API reference extracted from the current `Sources/`, Eduardo as the reference
character, a fill-in skeleton that already compiles, the output contract and your concept. It prints its size and a
token estimate (about 17k tokens; real tokenizers count Turkish and code higher, so plan for ~25k).

- `--compact` drops the art bible's registration and preview sections (§10-§11) for small-context models.
- If it stops with "could not find …", the sources changed shape. Fix the extraction in `build_brief.py` (and run
  `--selftest`) instead of editing the brief by hand, so the next brief stays current.
- Regenerate the brief only when the concept or the shared code (`Character.swift`, `Drawing/`) changes; feedback rounds reuse it.

## 3. Artist

Give the artist the brief and, later, feedback. Nothing else: no file paths, no repo access, no tools, no summaries of
the brief. The point is that the artist works from the brief alone, so the same loop works with a local model.

**Small Claude model through the CLI** (the closest stand-in for a local model; use it to test the loop):

```bash
python3 .claude/skills/dockpet-character/scripts/ask_llm.py --claude haiku --brief <dir>/brief.md --out <dir>/reply-1.md
python3 .claude/skills/dockpet-character/scripts/ask_llm.py --claude haiku --brief <dir>/brief.md \
  --feedback <dir>/feedback-1.md --previous <dir>/reply-1.md --out <dir>/reply-2.md
```

It runs `claude -p` from an empty folder with no tools, settings, skills or MCP, with the brief as the system prompt.
Don't run `claude -p --agent dockpet-character-artist` from the repo instead: that session loads CLAUDE.md, AGENTS.md,
auto-memory, hooks and the repo's file map and git status, so the artist no longer works from the brief alone.

**Claude subagent.** Read `brief.md` and call the Agent tool with `subagent_type: "dockpet-character-artist"` and the
brief's full text, unchanged, as the prompt. Save the returned text as `reply-1.md`. For feedback rounds, continue the
same agent with SendMessage and send only the feedback (it still has the brief). If it can't be continued, start a new
one with the brief followed by `# Feedback` and the feedback file. The agent file sets `omitClaudeMd: true` and denies
every tool, but a subagent may still get memory, hooks and the working directory. So it is not a clean test of the
brief; prefer `ask_llm.py --claude` when that matters.

**Local LLM.** Set the server and model, then:

```bash
export DOCKPET_LLM_URL=http://127.0.0.1:11434/v1 DOCKPET_LLM_MODEL=qwen2.5-coder:32b   # optional: DOCKPET_LLM_KEY, DOCKPET_LLM_TEMPERATURE (0.2)
python3 .claude/skills/dockpet-character/scripts/ask_llm.py --brief <dir>/brief.md --out <dir>/reply-1.md
python3 .claude/skills/dockpet-character/scripts/ask_llm.py --brief <dir>/brief.md --feedback <dir>/feedback-1.md \
  --previous <dir>/reply-1.md --out <dir>/reply-2.md
```

The model needs a context window of at least ~32k tokens: Ollama cuts long prompts silently (raise
`OLLAMA_CONTEXT_LENGTH` or `num_ctx`), LM Studio needs the context length set when loading. `ask_llm.py` warns when
the server read far fewer prompt tokens than the brief has, or when the reply was cut off. Each call is stateless, so
feedback rounds pass `--previous` with the artist's last reply; `ask_llm.py` appends it under `# Your previous reply`.

## 4. Parse

```bash
python3 .claude/skills/dockpet-character/scripts/parse_reply.py <dir>/reply-N.md --case <case> --out-dir <dir>/blocks-N
```

It splits the reply into `art.swift`, `charfx.swift`, `handpal.swift`, `meta.json`, `selfcheck.txt` and checks the
contract. **ERROR** lines (missing block, wrong signature, JSON that doesn't parse, `brainHit` under 300 x 120, writes to
`s`, cut-off code) go straight back to the artist as feedback; don't integrate a broken reply. **WARN** lines point at
art bible §7 states the code never reads; keep them for the audit, they are often real gaps.

## 5. Integrate

You do this, not the artist: it is plumbing that needs the repo. Art bible §10 lists every field. Shared code never
names a character, so a new character touches only its own folder and two lines in `Registry.swift`.

For a new character, start with the scaffold instead of writing these files by hand (art bible §10, "Kurulum"):

```bash
scripts/new-character.sh <case> <Name>        # e.g. scripts/new-character.sh dikenli Dikenli
```

It checks the name (lowercase ASCII, not an existing `CharKind`, not already declared, no clash with the quirk, move and
preview names it adds), then writes the art file (the brief's Part E skeleton, so it already builds and renders), the
`<Case>.swift` file in Eduardo's layout and the two `Registry.swift` lines. Every value you still have to supply is
marked `// DOLDUR: <what>`. The app builds and `--render` works with them, but `swift test` (so `scripts/check.sh`) fails
with one `Karakter iskeleti bitmedi, doldurup işareti sil: <file>:<line> <what>` line per marker until none is left.
The scaffold names the quirks `<case>Quirk1…3`, as the skeleton and the brief do; if the artist renames them, rename them in
`<Case>.swift` too. A rework doesn't use the scaffold: the character's files already exist.

Fill the markers from these sources, using Eduardo's folder as the pattern:

| Where | From |
| --- | --- |
| `Sources/Characters/<Case>/<Case>Art.swift` | `integrate.py` (below) writes it from `art.swift`, `charfx.swift`, `handpal.swift` |
| `Registry.swift`: a `case` in `CharKind` (its place sets the order in Settings) and a `case .<case>: return .<case>` line in `def` | `scripts/new-character.sh` writes them from the concept's `case:` |
| `<Case>.swift`: `extension CharacterDef { static let <case> = CharacterDef(...) }` with `title`, `askLabel`, `genitive`, `dative`, `jokeWord`, `persona`, `burst` | `meta.json`; check the Turkish suffixes yourself |
| same: `fx: .<case>, draw: draw<Name>` | the art file |
| same: `brainHit: .rect(CGRect(…))` (or `.custom(...)` when the object moves on its own, like Mochi's), `punchReach` (only if not 100), `highFivePalm`, `bodyHalf` (only if not 54) | `meta.json` `brainHit`/`punchReach`; measure the palm on `x_nah`/a high-five preview |
| same: `quirks: [Quirk(act:, title:, duration:, tick:)]` + `extension PetAct { static let … }` + the `tick…` methods in `extension PetController` | `meta.json` `quirks`. `title` is the Turkish name in Settings › Kısayollar, where each quirk gets ⌃⌥1, ⌃⌥2… Write the ticks like Eduardo's: `actLook`, `squint`, `headV`/`brainV` kicks, `flash` |
| same: `moves: [VisitMove(action:, title:, icon:, duration:, fallback:, run:)]` + `extension VisitAction { static let … }` + the `guest…` functions; `marks`/`props` for a host mark or a carried object | `meta.json` `visits`, art bible §9 |
| same: hooks (`speech`, `laugh`, `chewOpens`, `beatSquash`, `drawLayer`, `drawOverHost`) | only if the character needs them; the defaults fit most |
| same: `previews` (`x_idle`, `x_look`, `x_drag`, `x_wave`, `x_hover`, `x_bored`, `x_sleep`, `x_angry`, `x_nah`, `x_rage`, one per quirk at its key moment, `x_hang_*` if the defaults hang wrong) and `visitPreviews` (`visit_highfive_x_…`, `visit_poke_x`, each special visit on Mochi and Komiser) | copy Eduardo's. The runner generates the rest for every `CharKind`: `x_walk`, `x_land`, `x_yawn`, `x_stretch`, `x_typing`, `x_pose`, `x_dizzy`, `x_finger`, `x_hang_*`, `x_win_*`, `x_designs`, `visit_punch_x`, `visit_hug_x_…`, `visit_pie_x`, `visit_slap_x`, `visit_bomb_*_x` |

The art file is the artist's: it is rewritten whole every round, the first time and every round after:

```bash
python3 .claude/skills/dockpet-character/scripts/integrate.py --case <case> --title <Name> --blocks <dir>/blocks-N
```

The scaffold writes `<Case>.swift` and the `Registry.swift` lines once; you fill its `// DOLDUR:` markers by hand and delete
each marker once its value is real (`swift test --filter RegistryTests` lists the ones left). When the quirk and move names
are final, add them and the case to the lists in `CompatibilityTests` (`AGENTS.md` §4). If you change anything inside the art file (a
typo, a missing cast), tell the artist in the next feedback so its next full reply keeps the fix.

`--render` checks the registry first and stops with `KAYIT HATASI:` lines on duplicate quirk, move, mark, prop or preview
names, or a quirk named like a fixed shortcut (`rage`, `nah`, …).

## 6. Build

```bash
./build.sh
```

Errors in your integration code: fix them yourself. Errors in the art block: send the artist only the compiler messages
and the offending source lines quoted as text (the artist can't see file names or line numbers), and ask for the complete
output contract again. Don't rewrite its drawing to make it compile.

## 7. Render and audit

```bash
DockPet.app/Contents/MacOS/DockPet --render .claude/character-work/<case>/previews-N
```

Render into a new, empty folder each round. This renders all ~610 PNGs in about 12 seconds and exits; it does not start
the pet. Open every preview art bible §11 lists for the character with
the Read tool and look at it. Then go through the §12 checklist item by item and write down each failure with a number.

```bash
DockPet.app/Contents/MacOS/DockPet --audit <case>
```

`--audit` measures the numeric §12 items (art bible §12 "Ölçüm" lists them: feet centre, height, base, every pose with
its glow inside the window, clickable object and `brainHit`, face anchors and `CharFX.top`, hug landing on the
partner's `hugRest`, `highFivePalm`) and prints PASS/FAIL with the measured value; exit code 1 on any FAIL. Each FAIL is
a feedback item with its number. It doesn't replace looking: the rest of §12 is checked on the previews. A deliberate design deviation goes into the character's `ruleExceptions` with a reason, only after the
user agrees; `--audit` then prints it as İSTİSNA instead of FAIL.

Renders are deterministic (particle seeds come from the preview's name, clocks are fixed), so two rounds can be compared
exactly: `swift scripts/pngdiff.swift <previews-1> <previews-2>` lists what changed and by how much (±1 is rounding).
Before the PR, commit and run `scripts/check.sh`: it builds the base (`origin/main`) in a temporary worktree and compares
all previews. A new character's previews show up as `YENİ`; a `FARK` on another character means your integration
touched shared code, so find out why before you go on.

Measure instead of guessing. Positions are easiest to compute from the code: an arm tip is
`(shoulder.x + side * L * sin a, shoulder.y + L * cos a)` with `L = armLength * reach` in SVG units
(angle `a` from hanging down, y grows downwards, `side` -1 on the left).
Single-character previews are 720 x 690 px (3x); pixel to SVG: `x = 455 + (px - 360) / 0.465`, `y = 792 - (618 - py) / 0.465`.
Visit previews are 1800 x 760 px (2x) with both characters near the middle; crop them before you look.

## 8. Feedback and iteration

Feedback is what turns a weak model's first try into a good character, so make each item something the artist can act
on without seeing the image. One problem per item: the preview, the measured value, the required value with its art
bible section, and the part of its code. Taste-only notes ("make it cuter") give a weak model nothing to change; name
the rule instead.

```markdown
Round 2 feedback. Fix these, keep everything else as it is, and reply with the complete output contract again.

1. dikenli_wave.png: the open palm ends at y 252 (shoulder y 520 + 190 × 1.5 × cos 160°), above the head; §7 wants it
   in front of the face (face centre about y 400). Lower the wave angle to 115° (palm y 400) and keep the reach at 1.5.
2. visit_hug_dikenli.png: the hug hand lands on the partner's eye (y 400); it must rest on the shoulder, about y 560 (§8.4).
   Lower the hug angle or the hug reach.
3. dikenli_angry.png: the face plate stays light green; anger blush must cover it (§7, angerTintAlpha). Paint the tint
   after the face plate.
```

A weak artist applies feedback literally, wrong numbers included: check every value you prescribe against the art bible
(§3's 40-unit minimum, the window) before you send it. Give replacement code lines or paths where you can.
With `ask_llm.py`, pass `--previous` with its last reply (each call is stateless). Save each round as `feedback-N.md`,
then go back to step 3. If the same item fails three rounds in a
row, make that one change yourself and say so in the PR.

## 9. Pull request

Follow `AGENTS.md` §2 exactly; the PR isn't opened until every item holds:

1. Re-read `docs/art-bible.md` from start to end (not from memory) and check each item against the code and previews.
2. `./build.sh` builds without errors.
3. Render the previews and open every §11 preview for the character.
4. Paste the `--audit <case>` output into the PR description: it is the evidence for the measured items.
5. Copy the §12 **Son kontrol** list into the PR description verbatim, tick every item and give its evidence next to
   it: the `--audit` line, `<file>:LINE` (for example `Sources/Characters/Dikenli/DikenliArt.swift:120`) or the
   preview file name. A tick without evidence doesn't count.
6. Check the §12 **Yasak** list one by one and write "Yasaklar: kontrol edildi, hiçbiri yok".
7. Say who drew it (the subagent or the local model's name) and how many feedback rounds it took.
8. Run `scripts/check.sh` on the committed branch and paste its summary (`AGENTS.md` §4); explain every `FARK` line.

No `v*` tags, no `gh release`, no version changes, before or after the PR. If an item can't be satisfied, don't open
the PR: tell the user what fails and why.
