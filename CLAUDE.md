# Gaelic Football — Architecture & Conventions

A 2D Gaelic football game built in **Godot 4** with **GDScript**. Two career modes
sit on top of one shared simulation core.

> **Status: early development.** Structure, autoloads, input map, menu flow,
> the playable match scene and Manager Career seasons and Player Career exist.
> Quick Play is the quickest way to test the match. Stubs are marked
> with `TODO` and emit a `push_warning` so unfinished paths are obvious at runtime.

---

## Game modes

0. **Quick Play** — development shortcut. Opens the match-setup lobby (single
   player, or local multiplayer for 1–4 players), then a match with no career
   context. Career mode is `NONE`; no `CareerManager` data is used.
   Press **Esc** for the match menu. Remove or hide this button once
   career modes are implemented.
   **First Match** — a match on Easy that teaches each control as it comes up. See "The guided first match".
   **Championship** — the All-Ireland on its own with one county, or with friends. See "The championship on its own".
   **Classic Finishes** — the last minutes of famous matches, for medals. See "Classic finishes".
   **Training Ground** — drills for each control, on the match itself. See "Training ground".
1. **Manager Career** — Football-Manager-style. Run a club or county team:
   tactics, squad, fixtures, transfers. Play matches yourself or simulate them.
2. **Player Career** — control one player across their whole career in the Pro World:
   training, a place in the team, contracts, moves and awards.

Career modes (1 & 2) read from the **same** career save (`Career` resource). The
mode only changes which slice the UI exposes — not the underlying data model.
This is deliberate: it keeps systems shared and makes multiplayer feasible later.

---

## Folder structure

```
res://
├── project.godot          # Config, autoloads, input map
├── CLAUDE.md
├── docs/                  # Designs for what comes next (career-design.md)
├── autoloads/             # Global singletons (registered in project.godot)
│   ├── game_manager.gd    #   top-level state + scene routing
│   ├── career_manager.gd  #   owns the active career save & career systems
│   ├── match_engine.gd    #   match results: simulate() or play()
│   └── ui_audio.gd        #   menu sounds, for every button by itself
├── scenes/                # Gameplay scenes (visual, interactive)
│   ├── match/             #   the playable 2D match (presentation only)
│   ├── finishes/          #   the match picked up near its end, for a medal
│   └── training/          #   the training ground: the match with drills in place of the game; and the guided first match
├── ui/                    # Menus & HUD
│   ├── theme/             #   menu_theme.tres, the look of every menu
│   ├── menu_backdrop/     #   the stadium behind each menu
│   ├── main_menu/
│   ├── career_start/      #   pick a county, continue a career, or join a friend's
│   ├── manager_creator/   #   create a bainisteoir, or change one
│   ├── awards_view/       #   teams of the week and season, and who won what
│   ├── career_guide/      #   tips for somebody new to careers, in both hubs
│   ├── championship_start/ #  pick a county for the championship on its own, or carry on
│   ├── championship/      #   its home screen: next match, brackets, results
│   ├── finishes/          #   the list of classic finishes, and the medals won
│   ├── medal_icon/        #   a medal, in pixel art
│   ├── career_hub/        #   a career's home screen and its panels
│   ├── match_setup/       #   Quick Play lobby: mode + who plays for which team
│   ├── invite_panel/      #   asks somebody at another computer to play a match live
│   ├── live_setup/        #   lobby for a match with friends at their own computers
│   ├── player_start/      #   create a player, or continue a Player Career
│   ├── player_hub/        #   a Player Career's home screen and its panels
│   ├── player_look/       #   one player, large, for screens about them
│   ├── controls_page/     #   every control and what it does
│   ├── choice_row/        #   a row of buttons to pick one of
│   ├── setting_row/       #   one line of a settings screen: a name and a value
│   ├── settings/          #   difficulty, display, volume
│   ├── match_menu/        #   the menu over a paused match
│   ├── tactics_editor/    #   formation, instructions, restart runs, saved tactics
│   ├── break_board/       #   the scoreboard at half time and full time
│   ├── match_report/      #   scorers, ratings and team totals of a match
│   ├── training_menu/     #   the list of drills
│   └── watch_bar/         #   speed controls under a watched match
├── systems/               # Career/data systems — NON-visual logic & data
│   ├── appearance/        #   invents looks and kits, picks kits for a match
│   ├── career/            #   Career root save object, league rules, saving
│   └── data/              #   data resources: PlayerData, ClubData, FixtureData,
│                          #   MatchConfig, MatchPlayerSlot
│   ├── finishes/          #   the classic finishes as data, and the medals won
│   ├── audio/             #   SoundTakes: loads sounds with several takes
│   ├── training/          #   which drills are done, what each control does and what to call it
│   └── network/           #   careers and matches shared between computers
├── assets/                # Art, audio, fonts
│   ├── audio/             #   all sound, made by tools/audio/ (see SOURCES.md there)
│   ├── fonts/             #   the pixel fonts (Jersey 10 and 15, open licence)
│   └── sprites/           #   player sheets and crowd, made by tools/sprites/; menu
│                          #   controls, made by tools/ui/
├── tools/                 # Asset pipelines run outside Godot (ignored by the editor)
│   ├── audio/             #   Python script that makes the sounds, and one that measures them
│   ├── sprites/           #   Blender script for the players, Pillow script for the crowd
│   ├── tactics/           #   measures what each tactical choice does
│   ├── package/           #   makes the Windows version, as a zip to hand to a friend
│   └── ui/                #   draws the menu controls and builds the theme
└── icon.svg
```

**Rule of thumb for where code goes:**
- Draws to screen or takes input → `scenes/` or `ui/`.
- Pure logic or data, no nodes → `systems/`.
- Global, single-instance, reachable everywhere → `autoloads/`.

---

## Scene structure

Scenes are grouped by purpose, not by feature:

```
scenes/match/       — the playable 2D match (CharacterBody2D players, ball, pitch)
ui/main_menu/       — main menu
ui/match_setup/     — Quick Play lobby (mode choice, team selection)
ui/settings/        — settings screen
ui/[feature]/       — one subfolder per screen or reusable HUD widget
```

**Within a scene folder**, always keep `.tscn` and `.gd` together and named
identically (`match.tscn` + `match.gd`). One script per scene root — if a child
node needs significant logic, extract it to its own sub-scene rather than
attaching a second script to the same tree.

**Menu look.** `ui/theme/menu_theme.tres` is the theme for the whole project, so plain
Godot controls are already in pixel art: don't set fonts, colours or styleboxes on nodes.
Set `theme_type_variation` instead: `TitleLabel`, `SubtitleLabel` (a long title), `HeadingLabel` and `SmallLabel` for text, `TipLabel` for small text to be noticed,
`SmallButton` for a button in a crowded list, `HighlightPanel` for a selected row, `WellPanel` for a sunken area. Make
`menu_backdrop.tscn` the first child of a full-screen menu, with a higher `dim` for more
text. The theme is generated, so change `tools/ui/build_theme.gd` (or `draw_controls.py`
for the pictures) and run it, rather than editing the `.tres`. Everything must work with a
mouse, a keyboard and a controller, so give one control the focus in `_ready()`. Add a
`FocusKeeper` to a screen whose buttons are replaced or hidden, so the focus is never lost. Check with
`godot --headless --fixed-fps 60 --path . -s tests/screens_test_cli.gd`, and add new screens to it.

**Controls in words.** `ControlGuide` (`systems/training/`) is the one list of controls and what they do, for
`ControlsPage` (How to Play and the match menu) and for `ControlBar`, the line at the foot of a match, which
`match_scene._moment_of()` picks (the `OWN` moments are for a Player Career, where nobody changes player). `HintProgress` counts what somebody has done, and each reminder
goes once they know it (`GameSettings.reminders`); it goes by the words, so changing them shows it again. When a control changes, change it there, in the drills, `tutorial.gd` and `CONTROLS.md`.

**Settings.** `GameManager.settings` is a `GameSettings` (`systems/settings/`), saved in
`user://settings.cfg`, for choices that belong to this computer rather than to a career. For
a new one, add a field there and a `SettingRow` to `settings.tscn`. Check the menus with
`godot --headless --fixed-fps 60 --path . -s tests/menu_test_cli.gd`.

**Scene responsibilities:**
- Read career data from `CareerManager` (via passed references or signals).
- Render, animate, play sound.
- Translate player input into calls on `CareerManager` or `MatchEngine`.
- Never own persistent state — destroy cleanly on `queue_free()`.

**Adding a new scene:**
1. Create `ui/[name]/[name].tscn` (menu) or `scenes/[name]/[name].tscn` (gameplay).
2. Add a `const SCENE_[NAME]` path constant in `game_manager.gd` and a routing
   method (`open_[name]()`). Do not call `change_scene_to_file()` directly.
3. Wire navigation: the scene that opens it calls `GameManager.open_[name]()`;
   the scene itself calls `GameManager.return_to_*()` to exit.
4. Register any persistent data the scene needs in `systems/data/` first.

---

## Data layer

All persistent game state lives in **Resource subclasses** under `systems/`:

| Class          | File                            | Contains                               |
|----------------|---------------------------------|----------------------------------------|
| `Career`       | `systems/career/career.gd`      | Root save object — owns everything below |
| `ClubData`     | `systems/data/club_data.gd`     | Club/county identity + squad           |
| `PlayerData`   | `systems/data/player_data.gd`   | Player attributes                      |
| `KitData`      | `systems/data/kit_data.gd`      | One jersey, shorts and socks design    |
| `LookData`     | `systems/data/look_data.gd`     | What a player looks like               |
| `RestartRun`   | `systems/data/restart_run.gd`   | One player's run at a kickout or free  |
| `FixtureData`  | `systems/data/fixture_data.gd`  | Scheduled match + result               |
| `MatchReport`  | `systems/data/match_report.gd`  | Scorers and every player's numbers     |
| `TeamMatchStats` | `systems/data/team_match_stats.gd` | What a team did in a match, to show how its tactics worked |
| `PlayerSeasonStats` | `systems/data/player_season_stats.gd` | A player's totals for a season |
| `LeagueData`   | `systems/data/league_data.gd`   | One league's name and shape            |
| `ManagerDecision` | `systems/data/manager_decision.gd` | One thing a manager decided      |
| `ScoutReport`  | `systems/data/scout_report.gd` | What scouts know about one player      |
| `ManagerData`  | `systems/data/manager_data.gd`  | One person managing a club, their inbox and dealings |
| `ManagerProfile` | `systems/data/manager_profile.gd` | Who a manager is, and their skills |
| `PlayerLifeData` | `systems/data/player_life_data.gd` | A Player Career's own player: plans, fame, money |
| `PlayerCareerRecord` | `systems/data/player_career_record.gd` | How one season of theirs went |
| `ClubSpell`    | `systems/data/club_spell.gd`    | What they did for one club in a season |
| `CareerMoment` | `systems/data/career_moment.gd` | A day of theirs worth remembering      |
| `SeasonRecord` | `systems/data/season_record.gd` | How a finished season went             |

`MatchConfig` (`match_config.gd`) and its `MatchPlayerSlot`s
(`match_player_slot.gd`) also live in `systems/data/`. They describe one match's
human seats, not career state, and are not part of the save. Nor is a `MatchOccasion` (`match_occasion.gd`), where
and before whom a match is played.

**How scripts access data:**
- `CareerManager.active_career` is the single live instance.
- Scenes receive data via method arguments or by connecting to `CareerManager`
  signals — they do not reach into `CareerManager` directly (no
  `CareerManager.active_career.clubs[0].squad`-style chains in scene scripts).
- `MatchEngine` receives `ClubData` objects passed to it; it does not look up
  clubs itself.

**Where data does NOT live:**
- Not in autoload member variables (except `CareerManager.active_career`).
- Not in scene `@export` vars that aren't wired through `CareerManager`.
- Not in a `Dictionary` or `Array` with loose string keys — use typed `Resource`
  fields so the schema is visible and serialisation is guaranteed.

---

## Autoloads (the three pillars)

| Singleton        | Responsibility                                              | Must NOT do                          |
|------------------|-------------------------------------------------------------|--------------------------------------|
| `GameManager`    | High-level state machine, scene routing, chosen career mode | Domain logic (squads, match maths)   |
| `CareerManager`  | Owns the active `Career`; save/load; calendar; transfers    | Render anything                      |
| `MatchEngine`    | Produce match results (headless sim **or** hand off to play)| Render or read input (lives in scene)|

A fourth, `UiAudio`, only plays menu sounds. It is an autoload so that a click outlives the
menu that made it.

Keep autoloads thin and few. They are global state — every one added is a
dependency everything can reach into. Prefer plain `Resource`/`Node` classes in
`systems/` and pass them around explicitly.

---

## Design principles

1. **Simulation ≠ presentation.** `MatchEngine.simulate()` is deterministic and
   headless; `MatchEngine.play()` hands off to the match *scene*. Both return the
   **same result shape** (`{home_score, away_score, report}`, where a score is
   `{goals, points}` and `report` is a `MatchReport`, and `extra_time` and `penalties` when there were any). Leagues, stats and multiplayer never care which path ran.
2. **Data is Resources.** Everything persistent (`PlayerData`, `ClubData`,
   `FixtureData`, `Career`) is a `Resource` with `@export`ed fields and no
   behaviour. Free serialisation → easy saves and network transfer.
3. **One shared career model.** Manager and Player modes are views over the same
   `Career`. Don't fork the data model per mode.
4. **Route through GameManager.** Scene changes go through
   `GameManager.change_scene()`, not scattered `change_scene_to_file()` calls, so
   transitions/loading/sync have a single home.
5. **Controller-first input.** Use named input actions only — never hard-code
   keys or buttons in gameplay code. Adding a new action means adding it to the
   input map, not branching on raw events.

---

## Multiplayer design principle

Network careers — multiple users running parallel careers simultaneously, like
FM network mode — are a planned feature. Every decision below is made with that
in mind.

**Rules that must hold now, before multiplayer exists:**

1. **All career state is JSON-serialisable and owned by a named profile.**
   `Career` (and everything it references) must round-trip cleanly through
   `JSON.stringify` / `JSON.parse`. This means: no Node references, no
   `Callable`s, no GDScript objects with hidden state stored in `Career` fields.
   When multiplayer lands, each peer's career is identified by a player profile
   name; the server is the authority; peers replicate from it.

2. **No career state in scenes.** Scenes are created and destroyed. Any state
   that matters beyond a scene's lifetime belongs in `CareerManager.active_career`,
   not in a node's member variable.

3. **Deterministic simulation.** `MatchEngine.simulate(home, away, seed)` must
   produce identical output for the same inputs on every peer. No `randf()` or
   `Time.get_unix_time_from_system()` — use the seeded `RandomNumberGenerator`
   from `systems/` passed explicitly.

4. **Single authority per career.** `CareerManager` owns and mutates the
   `Career`. Scenes read from it (via signals or passed references) but never
   write to it directly. This is the invariant that makes a future server/client
   split straightforward.

Avoid anything that fights this: global mutable state in scene scripts,
non-deterministic match logic, or business logic that assumes a single local user.

---

## Coding conventions (GDScript)

- **Typed GDScript everywhere**: `var x: int`, `func f(a: String) -> void:`.
- **Naming**: files & vars/functions `snake_case`; classes & nodes `PascalCase`;
  constants & enum members `CONSTANT_CASE`; private members prefixed `_`.
- **`class_name`** for data/system types so they're usable as `@export` types.
- **Signals over polling**: managers emit (`state_changed`, `day_advanced`,
  `match_finished`); UI connects. Don't reach up into managers' internals.
- **Unique node names** (`%NodeName`) for nodes a script touches; wire button
  presses via scene `[connection]`s to `_on_*` handler methods.
- **Doc comments** with `##` on every script and public member.
- **Tabs** for indentation (Godot default). Two blank lines between funcs.

### Adding a feature — the pattern
1. New persistent data? Add/extend a `Resource` in `systems/data/`.
2. New logic? Plain class in `systems/`, or extend the relevant autoload (only if
   it's genuinely global). Emit a signal for results.
3. New screen? A scene under `ui/` (menu) or `scenes/` (gameplay); reach it via
   `GameManager`.
4. New control? Add a named action to the input map; read it by name.

---

## What NOT to do

These are the failure modes most likely to make the codebase hard to extend or
break multiplayer later. Treat them as hard rules.

**1. Do not hardcode career state in scenes.**
```gdscript
# BAD — state lives on the node; lost when the scene reloads or another player
#        loads their career
var current_club: ClubData

# GOOD — read from the authority; the scene is stateless
var current_club: ClubData:
	get: return CareerManager.active_career.managed_club
```

**2. Do not use autoloads for gameplay logic.**
Autoloads are global state. Logic that belongs to one match, one career, or one
screen should live in a system class or scene script and be passed around
explicitly. If you find yourself adding a `var current_ball_holder: PlayerData`
to `GameManager`, stop — it belongs in the match scene or a match-state object.

**3. Do not call `change_scene_to_file()` outside `GameManager`.**
Scattered scene changes make transitions, loading screens, and network sync
impossible to retrofit. Always route through `GameManager.change_scene()`.

**4. Do not store non-serialisable values in `Career` or its children.**
Node references, `Callable`s, and engine objects that don't survive
`ResourceSaver` / `JSON` will silently break saves and future network sync. Keep
`Career` and its Resource tree pure data: primitives, typed arrays, and other
Resources only.

**5. Do not use `randf()` or wall-clock time in simulation paths.**
`MatchEngine.simulate()` must be deterministic. Use a `RandomNumberGenerator`
initialised with the fixture seed and pass it explicitly through the call chain.

---

## Manager Career

**Where the career modes are going**, the build order and what each step needs is in
`docs/career-design.md`. Read it before building anything for careers, and update it when a step
is done.

`GameManager.start_manager_career()` opens `ui/career_start/` (continue a career, or pick a club),
then `ui/career_hub/`, whose panels are handed the `Career` and report presses as signals.

- **Two worlds.** `Career.world` is `COUNTY` (`CountyWorld`: 32 counties) or `PRO` (`ProWorld`: 70
  made-up clubs in seven leagues, with contracts and wages). A rule that differs between them goes in
  `systems/career/`, never in a screen.
- **Leagues are data.** `Career.leagues` holds `LeagueData`; a league's number is its place there,
  from 1, and is `ClubData.division` and `FixtureData.division`. `Career.current_round` is the week
  being played, the same for every league. `Calendar` turns weeks into dates.
- **Rules** are pure functions in `systems/career/`: `LeagueRules` (fixtures, tables, finals,
  promotion), `CupRules` (the World Club Cup), `ChampionshipRules` (the counties' provinces, All-Ireland
  series and Tailteann Cup, whose matches have `FixtureData.cup` set), `CareerFactory` (new careers and new seasons), `PlayerFactory` and `PlayerGrowth` (making
  up and ageing players), `PlayerMarket` (value and wages), `SquadRules` (ratings and picking a team).
  Tables and values are always worked out, never stored.
- **Level matches.** `MatchEnding` (`systems/match/match_ending.gd`) holds the periods of a match and what follows
  a draw, and `Shootout` the penalties, for the played match, `MatchRunner` and `MatchSimulator`. A new caller must
  pass on `ChampionshipRules.ending_of(fixture)`. A level provincial or All-Ireland final is replayed in a week of its
  own, which moves the rounds after it: so ask `ChampionshipRules.week_of()`, `round_at()` and `Calendar.day_of()`,
  never count weeks. A played shoot-out is the `SHOOTOUT` play state of the match scene. `PenaltyDuel` is an AI's kick against a
  person in goal: `TELL` is how long they have to read it. Use `LeagueRules.outcome()` for who won, as the scores of a shoot-out are level. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/level_match_test_cli.gd`.
- **Managers.** `Career.managers` holds a `ManagerData` for each person, up to eight, and
  `Career.seat` is whose turn it is. `managed_club`, `inbox`, `talks`, `is_sacked` and so on are that manager's.
  Run a rule about "the manager" with `Managers.each_in_turn()` or `as_manager_of()`, ask
  `Managers.is_run_by_a_person(career, club)` to know if the computer decides for a club, and tell people things
  with `Inbox.tell()` or `tell_everyone()`. A career with one manager must play exactly as if there were no others.
- **The bainisteoir.** `ManagerData.profile` is a `ManagerProfile` (look, home, background, skills), or null for
  somebody who hasn't said who they are. `Bainisteoir` has the rules: skills are asked about through its functions,
  which give the ordinary value for the computer's clubs, so a skill of 0 must change nothing. `ManagerForm` is what
  is filled in, and `ui/manager_creator/` the page, at the start of a career and in the hub.
- **The press.** `Press` books interviews when a week ends and carries out the answers. The questions are data: add a
  row to `PressQuestions.ALL`. `People` makes up everyone around a club or a paper who doesn't play, from the career's seed, and
  `PlayerLook` with `close_up` set draws their portrait.
- **Mail.** `Inbox.post()` and the rest take the job of whoever writes, from `People`; the secretary signs what nobody
  else does. `Mail` writes the assistant's briefing before each match, notes, and now and then a decision from
  `MailEvents.ALL`, which is data: add a row there.
- **Talking and helpers.** `ManManagement` has words with players and the team talk; `Backroom` the people a manager hires
  (`ClubData.staff`). Both change nothing where nobody uses them, which is every computer's club. A screen explains
  how somebody will play with `SquadLife.match_reasons()`, which must add up to `match_factor()`.
- **The dressing room.** `Nature` is what a player is like, worked out from their id, with the same small effects at every
  club that come out level over everybody. `DressingRoom` has standing, the captain (`ClubData.captain`), leaders and who learns from
  whom (`PlayerData.teacher`). Where nobody has picked a captain or a pair, which is every computer's club, nothing changes.
  `SquadLife.morale_settles()` is where a squad's morale goes by itself.
- **Building and asking.** `Facilities` is what a manager has built (stand, training ground, academy; a county only a training
  ground), one at a time over weeks. `BoardFavours` is what they can ask the board for, once a season each. Neither has any luck in
  it: `problem()` says why not, and favours, and a county's building, are paid for in `board_confidence`. Computer clubs ask for nothing,
  and build by `ClubBuilders`: from money to spare or a very happy county board, and one deep in debt loses a level (`cut_back()`).
- **Falling out.** `FallingOut` is players who stop speaking to their manager or to each other, only at clubs people manage. The first is never
  luck: call `upset()` with a `Cause` for anything new a manager does that a player would mind, and it fades with time and games. Sitting on
  the bench alone never gets there, as they ask for games first. It touches morale, and new contracts, and nothing in a match. `forget()` when somebody
  leaves a squad (`SquadRules.remove()` does it). `unsettle()` puts a few good players elsewhere up for sale before each window. Check with
  `godot --headless --path . -s tests/falling_out_test_cli.gd`, which does the building too.
- **Derbies.** `Derbies` has each club's rivals, as data. A derby moves a manager's morale and board a little more and fills the ground.
- **Season preview.** `SeasonPreview` is a newspaper's guess at the table, mailed as a season starts and kept on the History page. No rule goes by it.
- **Not a chore.** A weekly job must be one that `Delegation` can hand to the assistant, who does it safely every week. The front page
  asks for at most one thing to set up at a time.
- **The next team.** `ui/career_hub/opposition_panel` shows who is played next, from `Scouting`, `Mail` and `SquadRules.line_ratings()`.
  Another person's line-up and tactics are never shown.
- **Looking back.** `CareerHistory` keeps each manager's seasons, records and longest servants, by name, and
  `SeasonAwards` picks the team of the week, manager of the month and the awards of a season (`Career.awards`). A Player
  Career's awards are `AwardRules`. `ui/career_hub/history_panel` shows them all.
- **Taking turns.** In a shared career each manager ends their week with `CareerManager.finish_turn()`, and the
  round closes when all have. `turn_changed` puts up the hub's `Handover`, so nobody sees another's business.
  When two managers meet, the second to finish chooses: `MatchConfig.both_managed`, with the Quick Play lobby
  (`GameManager.open_match_lobby()`) to say who plays. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/taking_turns_test_cli.gd`.
- **Sharing between computers.** The host's `CareerManager` is the only one that changes the career. A guest's
  `decide()` sends the decision, and both carry it out when the host allows it, so `DecisionRules` must do the same
  on both: any chance in it has to come from the career. Everyone gets the whole career again each week. So never
  use the result of `decide()` straight away in a screen: listen to `team_changed`, and to `others_changed` for what
  somebody else did. A change to a career that isn't a decision must only be made by the host, and sent with
  `CareerSession.send_career()`. `is_here(manager)` says who is at this computer; a manager whose computer has gone is
  played at the host's. `CareerSession` (`systems/network/`) is what the computers say, and `CareerLink` carries it;
  raise `CareerSession.PROTOCOL` when a message changes. Trust nothing a guest sends. Friends in other houses join
  through a tunnel's name and port (`CareerLink.split_address()`), which the tests stand in for with `tests/udp_tunnel.gd`. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/sharing_test_cli.gd`, which runs two copies of the game.
- **Decisions.** Everything a manager does is a `ManagerDecision` passed to `CareerManager.decide()`
  and carried out by `DecisionRules`, which must refuse anything not allowed. Name players and clubs
  by `id`. This is what computers sharing a career send to each other.
- **A week.** `WeekRules.finish_week()` does everything that happens when a week ends, in one step:
  missing results, `SquadLife` (energy, injuries, form, morale, training), fixtures, other clubs' teams.
  Add weekly systems there, each with its own random generator seeded with a name of its own.
- **How players are doing.** `SquadLife.match_factor(p)` is the one number a match needs: 1 when fresh and
  in ordinary form and spirits. Use `natural_rating()` for ability and `rating_today()` for picking.
- **Money and transfers** are for `PRO` careers only. `Finance` (income, budgets, the board),
  `ContractRules` (what players ask for), `TransferRules` (windows, prices, bids, moving players),
  `ClubAI` (other clubs' business) and `ProSeason` (retiring, contracts ending, youth, between seasons).
  Everything scales with `ClubData.reputation`. After changing any number, run
  `tests/pro_world_test_cli.gd` and look at its report: over ten seasons the leagues' ratings should stay
  near their clubs' strengths, few clubs should be in debt, and nobody should pile up years of wages.
  Move players only with `TransferRules.move()`, `ContractRules.let_go()` or `SquadRules.remove()`, which keep the
  line-up whole. Squads are not always 26.
- **Scouting.** `PlayerWords.place_in_squad()` says where somebody would stand in the squad. Show anything about a player at another club through `Scouting` (`rating()`, `estimate()`) or
  `PlayerWords.scouted_summary()`, never the real number. Potential is only ever words, `PlayerWords.promise()`.
  The rules themselves always use the real numbers.
- **Jobs.** `JobRules` sacks the manager, makes offers and moves them to another club, so `Career.managed_club` can
  change: never keep it between decisions. While `Career.is_sacked`, no week can be played.
- **County board.** `CountyBoard` sets each county's league and championship targets (`ClubData.aim_position` and
  `aim_championship`, a `CountyBoard.Reached`) and moves its `board_confidence`; `JobRules` acts on it. In `PRO`
  careers `Finance` does the same work.
- **Clubs in a county.** `CountyClubs`: each county a person manages has eight invented clubs in `Career.county_clubs`
  (never in `Career.clubs`), and a county player is the same `PlayerData` in both squads (`PlayerData.home_club`). So
  anything done to every player must not reach them twice. `ClubChampionship` is their autumn, after
  `LeagueRules.main_season_end()`, which is the end of the season for anything about counties; `last_round()` is the
  end of the year. Ask `LeagueRules.seen_fixtures()` for a week's matches to show.
  In an `AutumnClub` the manager runs a club for those weeks: `Career.managed_club` is the club, and
  `Managers.county_of()` or `CountyClubs.own_county()` the county. Its division is 0, so use `LeagueRules.table_of()`,
  `competition_name()` and `rivals_of()`. If it wins the county, `ProvincialClubs` adds weeks to the year.
  `ClubTerms` moves `ClubData.goodwill`, what a club thinks of the county manager. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/club_championship_test_cli.gd`.
- **Early deals.** `EarlyDeals`: once the last window has closed, a player in the last season of their contract can
  agree to join another club next season (`PlayerData.next_club`). `ProSeason.turn_over()` moves them.
- **Loans.** A borrowed player is in the squad they play for, with the owner in `PlayerData.loan_from`. Move them
  only through `LoanRules`, and leave them out of anything that sells, signs or releases.
- **Inbox.** `Inbox.post()` tells the manager something, `Inbox.ask()` wants an answer, which
  `Inbox.answer()` carries out. Injuries and recoveries go through `Inbox.team_news()`, which keeps a week's in one message. For a new kind of question, add a constant and a case there.
- **Lists of players** use `ui/player_table/`, and words about players come from `PlayerWords`.
- **Line-up.** `ClubData.squad[0..14]` is the starting fifteen in formation order; the rest
  are substitutes. The screens say what a change is worth with `SquadRules.swap_change()`, and `MatchSquad.change_worth()`
  during a match. What an attribute does is in `PlayerWords.WHAT_FOR`, which must stay true of the match.
- **Tactics.** `TacticsData` holds a formation, duties, instructions and restart runs. Every way
  to change one is a `TacticsEdits` kind, which are `ManagerDecision` kinds too. `TacticsChoices`
  has the three-way instructions; the middle option must match the `TacticsData` defaults. Only add one that
  changes the match in both `MatchRunner` and the match scene, and say what it does in plain words. What each choice,
  formation and role does is shown beside it from `TacticsEffects`, which is measured: when one changes, run
  `tools/tactics/measure.gd` and put its numbers there. Never write an effect that wasn't measured: a number under twice its standard error is written as 0.
  `ClubData.saved_tactics` holds named copies. Half of the AI clubs line out in a formation other than the
  traditional one.
- **Styles.** `TeamStyle` (`systems/match/team_style.gd`) is how a team the computer runs plays: patient, long ball, running,
  pressing, countering or shooting. Its `choices` are ordinary instructions; its `habits` aren't on any screen, and `MatchSquad.tactics_now()`
  adds them only where `reacts` is set, so a person's team never has them. `ClubStyles` says who has which, the same in every
  career, and a new manager brings another. Call `ClubStyles.give()` for any team that goes back to the computer. `TacticsEdits` ends a
  style. None may be stronger than another: measure `"style 1"` to `"style 6"` with `measure.gd`, and against a scripted person too,
  as they come out differently there. `LongBall` is the kick in on top of the full forward. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/team_style_test_cli.gd`.
- **Tactics editor.** `ui/tactics_editor/` is handed a team and reports edits as a kind and numbers.
  `PitchBoard` is the pitch, with `BoardSpot`s to pick up, and `PracticePitch` a live match by `MatchRunner` with the
  tactics being edited. Arrows for where players go come from `TeamPlanner.usual_spot()`. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/tactics_test_cli.gd`.
- **Saving.** `CareerStore` writes every exported field of every resource it can reach, so
  new fields need no work. Renaming a field or class loses it from existing saves. If old saves need
  changing, raise `CareerStore.VERSION` and add a step to `CareerUpgrade`; `tests/saves/` keeps a save
  from each version to test with. Careers are saved after every round and every change, each in its own
  file in `user://careers/`. The hubs say so when `CareerManager.can_save` is false. Call `pause_background()` before changing
  `save_path`, so that a change waiting to be saved goes to the career it was made in. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/saving_test_cli.gd`.
- **A round.** A simulated managed match uses `MatchRunner`, on one background thread, in menus only:
  GDScript on two threads runs at well under half speed. Every other match uses the instant
  `MatchSimulator`, whose scores and effect of ratings are set to match `MatchRunner`.
- **Player quality.** 50 is neutral everywhere, and evenly matched teams play as the constants
  say. Ability tells through `Referee.tackle_contest()`, `SHOOT_ACCURACY_SPREAD` and
  `PACE_SPREAD`: twelve rating points are worth about six points a match. A better team is better in every place at once,
  so `MatchSquad.even_out()` takes away half of the difference between two teams, and none within a team: without it 28 points of rating
  were worth 29 a match when played. Use `ability_in_play()` in a match, and `ability()` to judge a team's own choices.

Check with `godot --headless --path . -s tests/career_test_cli.gd`, `tests/bainisteoir_test_cli.gd` (the manager, press, mail, talks and backroom), `tests/pro_world_test_cli.gd` and
`tests/shared_career_test_cli.gd`.

---

## The championship on its own

`GameManager.open_championship_start()`, *Championship* on the main menu, plays the summer outside the careers, with one
county or with friends who each have one. It is a county `Career` with `is_championship_only` set, so `ChampionshipRules`, `CareerManager`, the match and
saving work as they do there.

- **What differs** is in `QuickChampionship`: the league is over before it starts, with instant results, as it decides the
  seeding, and `WeekRules.finish_week()` does nothing but results and the next draw. No tiredness, injuries, board or autumn.
- **One save**, `CareerManager.CHAMPIONSHIP_PATH`, never in the lists of careers. A new one replaces it.
- **Brackets.** `ChampionshipBracket` lays a competition out from the fixtures, and `bracket_view.gd` draws it. If the format in
  `ChampionshipRules` changes, change the sizes of the rounds there.
- **Friends** are `Managers`, here or at other computers, as in a shared career, with these differences. They gather first
  (`Career.is_gathering`), when they can change county, and play from the first round of the provinces. After that
  `QuickChampionship.rest_those_without_a_match()` sets `is_ready` for everybody a round needn't wait for, so nobody ends a week. When
  nobody has a match, it goes on once each has pressed on (`go_on()`), to the next match any of them have. Either of two who meet can start
  it, as there is nothing else to finish. There is no `Handover`, as there is nothing to hide.
- **Coming along.** Somebody without a match can play on a friend's team against the computer (`Meetings.TOGETHER`), or watch two friends
  who meet (`Meetings.COME`). They are `Meeting.guests`: they have no say in the team, and a match between friends never waits for
  them. At one computer, the lobby before the match lets anybody join either side.

Check with `godot --headless --fixed-fps 60 --path . -s tests/championship_test_cli.gd`, and
`godot --headless --path . -s tests/championship_friends_test_cli.gd`, *without* `--fixed-fps`, which runs three copies of the game.

---

## Classic finishes

`GameManager.open_finishes()`, *Classic Finishes* on the main menu, lists them, and `start_finish(id)` plays one:
`classic_finish.tscn` is `MatchScene.tscn` with a script that extends `match_scene.gd`. It changes where the match
starts (`_pick_up()`) and what is shown after it (`_show_result()`), and no rule in between.

- **The finishes are data**, in `Finishes`: add a function there and put it in `all()`. Each is a real match, so check the score,
  the time and what happened in reports, and never name a real player. `Finish.medal_for()` judges it, and `target()` puts it in words.
- **Always start from a dead ball**, as the clock waits and nobody is caught unready. A minute is 7.5 s of play. A team that is ahead
  is hard to catch, and one that is behind hardly scores from its own kickout: a free for them just outside the arc is a real threat.
- **Medals** are in `FinishRecords`, in `user://finishes.cfg`, by `id` and difficulty, and never part of a career.

Check with `godot --headless --fixed-fps 60 --path . -s tests/finishes_test_cli.gd`.

---

## Guiding somebody new to careers

`CareerGuide` (`systems/career/career_guide.gd`) holds all the words: what each hub page is for, and what is worth a look in
each of the first weeks, or when something new comes up later in the first season. Nothing waits for it, and no rule may
depend on it. What somebody has seen is in `GameSettings.seen_pages`, as it is the person who learns, not the career.

- **A page** is explained by `PageTip`, in the line above it, the first time it is opened, and with the ? button after that.
  A new hub button needs a line in `CareerGuide`, of two lines at most.
- **A week** is `WeekGuide`, on the front page. It leaves out pages already seen. The front page is short of room, so other
  things there make way for it.
- **When a rule changes**, check what these words say about it, and `_action_text()` in the two front pages.

Check with `godot --headless --fixed-fps 60 --path . -s tests/career_guide_test_cli.gd`.

---

## Player Career

`GameManager.start_player_career()` opens `ui/player_start/` (continue, or create a player and pick a
club), then `ui/player_hub/`, which shares the inbox, table, fixtures, stats and line-up panels with
`ui/career_hub/`. It is always a `PRO` career.

- **Who runs the club.** `Career.is_player_career()` is true when its `ManagerData` have a `player`.
  `Career.managed_club` is then the club they play for, `Managers.of()` is null for every club, and the
  computer runs them all. Leave rules that speak to a manager out of these careers.
- **Several people** can each have a player, taking turns as managers do. `controlled_player`, `player_life` and
  the inbox belong to whoever is in `Career.seat`. Never ask `p == career.controlled_player` in a rule about
  everyone: use `Managers.owner_of()`, and `each_playing()` for something that happens to each of them. The last of
  the people in a match to finish the week starts it (`can_kick_off()`), and `MatchSeats` asks who plays with what.
  Someone who retires stays in the list with `has_retired` set, and is skipped. From several computers it is shared as a Manager Career is:
  a new player arrives as a `PlayerForm`, which the host makes the player from. Two people can be at one club, so
  the seat says who decided or played, never the club. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/shared_players_online_test_cli.gd`.
- **A week** is `PlayerLife.after_week()`, called by `WeekRules`: trust, fame, energy, pay, then
  `PlayerEvents` (life around the game), then `PlayerDeals` (bids, contracts, moves). At the end of a season it
  files a `PlayerCareerRecord` and `AwardRules` gives the awards. `PlayerLife.train()` replaces the usual training.
- **Call-ups.** `SeriesRules` ends the season with the World Series: Ireland's four provinces and four other
  countries, picked from every club. Its teams are `Career.series_teams`, whose squads share the clubs'
  `PlayerData`, so never add them to `Career.clubs`. Ask `SeriesRules.team_of(career)` who the player is with this
  week, and use `managed_club` only for their club. Manager Careers have no teams there, and so no series.
- **Growth.** Good matches raise `PlayerData.potential` and training closes the gap to it.
- **Targets.** `MatchTargets` is what the manager asks for in the next match. It follows from the week and is never stored; the player
  picks how much to go for (`PlayerLifeData.aim`). `fill_in()` puts it on the seat, and the HUD counts it. Its amounts come
  from measured matches, so check them if the match balance changes. Instant results only have scores, so nothing else is judged there.
- **People.** `PlayerCircle` gives them a friend and a rival at the club, who stay until somebody moves; call `catch_up()` when
  squads have changed. Things that happen (`PlayerEvents.EVENTS`) are about those two, and `FROM` says who writes. A reporter's
  question is one of those too: `Press` and its interviews are for managers.
- **A season to aim for.** `Ambitions` asks what they want before each season, with three choices worked out from how things
  stand, and only counts what an instant result knows. `PlayerStory` keeps first times, round numbers and best matches
  (`CareerMoment`, `MatchMemory`), so call `remember()` for anything new worth looking back on. `ClubLegends` makes up the club records
  to break: about eight to ten seasons at one club for most, so check its ranges if scores change. Teams of the week and the
  list of awards are `SeasonAwards`, shown by `ui/awards_view/`, for managers too.
- **Trademarks** (`systems/match/trademarks.gd`) are up to three things their player is better at than the numbers say, picked at
  ratings of 60, 68 and 76 and kept in `PlayerData.trademarks`. The rules of the match ask about them beside the attribute, in the
  match scene and `MatchRunner` alike, and nobody else has any. A new one must be big enough to feel: check with
  `godot --headless --path . -s tests/trademarks_test_cli.gd`, which prints how big each is.
- **Their manager.** `ClubManagers` gives the manager of each computer's club a character, worked out from the seed and
  `ClubData.manager_terms`, that changes what earns a player trust. Any new way to gain or lose trust should go through it. Managers are
  sacked or leave only at clubs people play for. `Captaincy` is being asked to be captain and losing it; what a captain does is
  `DressingRoom`'s, and one on the pitch can give the half-time talk from the match menu (`match_scene.captains_team_at()`). Check with
  `godot --headless --fixed-fps 60 --path . -s tests/captaincy_test_cli.gd`.
- **Longer stories.** `StoryLines.STORIES` is data, like `PlayerEvents.EVENTS`, but each answer leads to a later step or an end. One goes on at a
  time, each once a career, and a week with a step in it has no other event. `Persona` is the kind of person their answers make them,
  counted in `PlayerEvents.apply()`, so carry out any new kind of answer through that. Check with
  `godot --headless --path . -s tests/story_lines_test_cli.gd`, which takes every answer of every story.
- **After playing.** `SecondCareer` turns the Player Career of somebody on their own who has retired into a Manager Career in the same
  world, a season on, saved in a file of its own. Whatever a Manager Career comes to need from its first day has to be set there too. Check
  with `godot --headless --fixed-fps 60 --path . -s tests/second_career_test_cli.gd`.
- **Money** buys `PlayerBelongings`, each with a small effect every week. Saves hold places in its lists, so only add to the end.
- **Training sessions.** `PlayerSession` is one drill a week on the training ground, opened with `MatchConfig.drill`. It counts
  tries and leaves `TrainingProgress` alone. In a shared career it is only for those who haven't finished their week.
- **Trust.** `PlayerData.trust` is what the manager thinks of a player, 50 for everyone else. It is worth up to
  `SquadRules.TRUST_WORTH` when picking the team and when an assistant makes substitutions.
- **Decisions** are `PlayerDecisions` kinds, sent with `CareerManager.decide_as_player()`. `DecisionRules`
  refuses a manager's.
- **A match.** `MatchPlayerSlot.player_id` ties a seat to one player: `match_scene._seat_own_players()` gives
  it that player while they are on the pitch, and speed controls while they aren't. Such a seat never switches
  player (`_roaming_humans_on()` leaves it out). `AIPlayer.is_own_player` lets team-mates pass to a person,
  `calling` brings the ball, and `_follow_play()` keeps their place when nobody steers. None of it may
  touch other matches.
- **Being found.** `AIPlayer._can_find()` decides whether team-mates can reach the person, and the arrow over them
  turns white (`is_open`) by the same rule, so the arrow is always true. A one-two has to be run on to
  (`RETURN_AHEAD`), or two players could pass to each other for ever. `PlaceGuide` rings where the team needs them.

- **Goalkeepers.** A person can be one (`"GK"`, last in `PlayerCareerFactory.POSITIONS`, as forms name positions by
  number). There is one place in goal, so rules help a person's keeper to games: `PlayerDeals.cover_in_goal()`, `_GAMBLE_ON_KEEPER`,
  `ClubAI._backs_keeper()` and `SquadRules.TRUST_WORTH_KEEPER`. Their tackling is called Saving (`PlayerWords.attribute_name()`), and
  `kickouts_kept`, `conceded`, `saves` and `clean_sheets` are what is counted. In a match they take every kickout; with
  `PLACE_KICKER` shooting they come up for the 45s and long frees; and holding `switch_player` hurries play at the far end
  (`_update_hurry()`), only in a match with one person. They dive by hand (`AIPlayer.saves_by_hand()`), and what they reach in
  time is saved, with no roll: `Goalkeeping.HAND_*` and `ShotPace.TO_SAVE` set how hard that is. `HAND_TELL` is worth the most: at 0.1 a
  script that reacts in 0.45 s saves half of a drill's shots, and one that takes 0.35 s nearly all. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/keeper_career_test_cli.gd`.

Check with `tests/shared_player_career_test_cli.gd` (with `--fixed-fps 60`), `tests/player_career_test_cli.gd` (whole careers, and prints how they went) and
`godot --headless --fixed-fps 60 --path . -s tests/own_player_test_cli.gd` (screens and matches).

---

## Matchday as a manager

A career match can be played, watched or simulated. `MatchConfig.managed_team` is the side with a
manager in charge; with no human seats as well, `is_watched()` is true and the AI plays for both.

- **Speed.** `match_scene._set_speed()` raises `Engine.time_scale` and the physics rate together,
  so a step is always 1/60 s of match and speed never changes a result. Use `PHYSICS_RATE` for the
  step, not `Engine.physics_ticks_per_second`.
- **Pause.** The `pause` action opens `MatchMenu`, which stops the scene tree. Timers in the match
  must stop too: `create_timer(seconds, false)`.

- **The team during a match** is a `MatchSquad` (`systems/match/match_squad.gd`) for each side, in
  the match scene and in `MatchRunner`: who is on, the bench, energy, and the tactics in use. It
  works on copies, so never change `ClubData` during a match. A manager's orders are
  `ManagerDecision`s given to `order()`. Tactics count at once; substitutions wait for
  `make_changes()`, called when the ball is dead. The `AIPlayer` stays with its place in the team
  (`jersey`) and `become()`s the substitute, who has their own `shirt` number. An assistant makes
  the changes for AI teams, and for a person who plays unless they turn it off.
- **Half-time talk.** `HalfTimeTalk` says what each thing does, from the lead and the difference in ratings at half time
  (`MatchSquad.reach_half_time()`), with no luck in it. It is a `MatchSquad` order from the match menu, at half time or after.
- **Tiredness** is `AIPlayer.ability` / `SimPlayer.ability`, which multiplies attributes, and is the
  same for both teams. Only career players tire. Any new use of an attribute must include it.
- **Reports.** `MatchRecorder` is told what happens by the match scene (from signals),
  `MatchRunner` and `MatchSimulator`, and keeps each player's `PlayerMatchStats` and the
  timeline. It never affects the match. `MatchRatings` turns them into a rating out of ten; if
  the match balance changes, keep each role averaging about 6.7. `WeekRules.file_report()`
  adds a report to `PlayerData.seasons` through `SeasonStats`, and keeps the whole of it only for
  the managed club's matches. `MatchReportView` shows one. `MatchReport.teams` counts what each team did
  (`TeamMatchStats`), and `TacticsReview` puts that beside its instructions. A new instruction needs a number there
  that shows whether it worked.

Check with `godot --headless --fixed-fps 60 --path . -s tests/matchday_test_cli.gd`.

---

## Training ground

`GameManager.open_training()` opens `scenes/training/training_ground.tscn`, which is `MatchScene.tscn` with
a script that extends `match_scene.gd`. So everything in it is the real match, at the chosen difficulty.

- **What it replaces.** Only what comes next in a match: scores, the ball going out, whistles and the clock. It
  overrides `_score_for_*`, `_check_out_of_bounds`, `_check_shot_block`, `_begin_restart_runs`, `_settle_high_ball`, `_judge_penalty`,
  `_next_penalty` and `_blow_whistle`. If you rename one of
  those in `match_scene.gd`, or give it other arguments, change it there too.
- **Drills** are `Drill`s, one script for each kind in `scenes/training/drills/`. A drill places players and judges the
  attempt with `ground.succeed()`, `fail()` or `try_again()`. It must never move the ball or decide a contest, so
  that drills stay right when the match is tuned. The one exception is `BlockDrill`, whose shooter is told to go
  for goal, because an AI taps over a point about half the time when its way is blocked. Add a new one to `TrainingGround.drills`, and play it in the test.
- **Words** name controls as `{tackle}`, which `ControlNames` fills in for the keyboard or controller in use. When a
  mechanic changes, check its drill's `how`, as well as `tutorial.gd` and `CONTROLS.md`.
- **Progress** is `TrainingProgress`, in `user://training.cfg`, by drill `id`. It is never part of a career.

Check with `godot --headless --fixed-fps 60 --path . -s tests/training_test_cli.gd`, which does every drill.

---

## The guided first match

`GameManager.open_first_match()` opens `scenes/training/first_match.tscn`: `MatchScene.tscn` with a script that extends
`match_scene.gd`, and changes nothing about the match. `FirstMatch` stops it for a `CoachCard` when a `Lesson`
(`systems/training/lesson.gd`, the words) first comes up.

- **The card is closed by the control it is about**, which `PlayerInput.catch_up()` then gives to the match as pressed.
  So a card must only come up when that press would work: mind waits such as `AIPlayer.GOAL_WAIT`.
- **Timed lessons** (tackle, dash, catch) stop the match at the right moment, and that go doesn't count: the
  next has to be timed. Something done before it is taught counts at once.
- **A new control** needs a `Lesson`, a moment in `_comes_up()` and something that calls `_did()`.

Check with `godot --headless --fixed-fps 60 --path . -s tests/first_match_test_cli.gd`, which plays one.

---

## Input map

Actions are defined in `project.godot` and edited via *Project Settings → Input
Map*. Gameplay must reference these names, never raw keys/buttons.

| Action      | Keyboard         | Controller                     | Notes                                      |
|-------------|------------------|--------------------------------|--------------------------------------------|
| `move_*`    | WASD             | Left stick                     |                                            |
| `pass`      | Left click       | A button                       | Tap = hand pass, struck as it is let go; hold = kick pass (power from hold). Under a high ball it punches |
| `shoot`     | Right click      | B button                       | Hold = point attempt (power from hold). The power bar has green, amber and red stages (`KickPower`): past the green a shot or kick pass strays. Score type is decided by the ball's actual arc height where it crosses the goal line (over the crossbar = point, under = goal), not by the attempt intent |
| `goal`      | Space            | Right bumper                   | With the ball: hold = goal attempt. Shares its button with `tackle`, so it is ignored for `AIPlayer.GOAL_WAIT` after getting the ball |
| `sprint`    | Shift            | Right trigger                  | Dash burst, for a block of the stamina bar at their feet, which holds two. Without a whole block there is none, and the bar flashes red. A player you take control of always has at least one. Numbers are in `DashRules` |
| `solo`      | C                | X button                       | Hop and solo in turn; both reset the carry step counter, and a solo slows the player for a moment |
| `tackle`    | F                | Right bumper                   | Near the opposing carrier a ring on them fills, fastest from dead ahead and slower with every degree round to behind. Press when they flash white to win the ball; gold, late or from behind, knocks it loose; early is a stumble that empties the ring. Play never stops. In front of somebody charging a kick, with no tackle on, it blocks (see Blocking a kick). Under a high ball it catches instead (see High balls) |
| `jockey`    | E (hold)         | Left trigger (hold)            | Without the ball: shadow the carrier at a contain speed, staying square to set up a tackle. With it: shield it (`ShieldRules`) |
| `team_press` | Space (hold)    | Y button (hold)                | Without the ball: the nearest team-mate goes straight at the carrier (`TeamPress`). Shares its key with `goal`, which needs the ball |
| `switch_player` | Q            | Button 9                       | On defence: take the player nearest the ball, or the next one out from it while the other side have a restart to take (`_switch_at_restart()`). With the ball: send a team-mate on a run (`LinkPlay`). With a restart of your own to take: send whoever they aim at on their run, or everybody when held (`_poll_restart_runs()`) |
| `quick_attack`, `quick_press`, `quick_sit_back` | 1, 2, 3 | D-pad up, right, down | The whole team, as play goes on. The same again stops it (`QuickTactics`) |
| `pause`     | Esc              | Start                          |                                            |
| aim dir     | Mouse position   | Player's facing direction      | No named action — read directly. Gamepad aims where the player faces; mouse aims at the cursor. |
| menu nav    | Arrows / WASD    | Left stick / D-pad (`ui_*`)    |                                            |
| menu accept | Enter / Space    | A button (`ui_accept`)         |                                            |
| menu back   | Esc              | B button (`ui_cancel`)         |                                            |

---

## Local multiplayer

- **Flow.** `GameManager.open_match_setup()` opens the lobby, which builds a
  `MatchConfig` (one `MatchPlayerSlot` per human) and passes it to
  `GameManager.start_match()`. The match scene spawns one `PlayerInput` per slot.
- **Limit.** `MatchConfig.MAX_SEATS` (4). The keyboard + mouse is one seat.
- **Input.** Human match input is read through the player's `PlayerInput`, which
  filters the named actions to one device. Don't read gameplay actions from the
  global `Input` singleton in `ai_player.gd` or `match_scene.gd`, or every device
  will drive every player.
- **Lobby exception.** The lobby reads raw keys and buttons because it needs to
  know which device pressed them, and join/leave have no named action.
- **Stopping.** Leaving the window, or a seat's controller coming out, opens the match menu
  (`_stop_for_seat()`). Check with
  `godot --headless --fixed-fps 60 --path . -s tests/controls_test_cli.gd`.
- **Control.** A human always takes over their team's ball carrier. With two or
  more on a team, a pass hands the receiver to a different human.

---

## Live matches between computers

`GameManager.open_live_setup()` opens the lobby. The host's computer runs the ordinary match scene. The others
show `guest_match.tscn`, which is `MatchScene.tscn` with a script that extends `match_scene.gd` and decides nothing.

- **What is sent.** Guests send an `InputFrame` a step (what is pressed and where they aim), each packet repeating
  the last few. The host sends a `MatchSnapshot` a step. Both may be lost. Everything that happens once (a sound, words
  on the HUD, a score) is a *cue*, which always arrives and carries the step it belongs to.
- **Adding to the match.** Something new to see goes in `MatchSnapshot` if it lasts, and in `MatchBroadcast.CUES` if it
  happens once: the node emits `cued` from that method. Otherwise guests never see it. Raise `LiveSession.PROTOCOL`.
- **Puppets.** On a guest's screen every `AIPlayer` and the `Ball` have `is_puppet` set: they are placed, and
  animate, but never decide, strike or collide. New rules in `AIPlayer._physics_process()` must stay out of it.
- **Hiding the delay.** Others are shown slightly late, smoothly. A guest's own player moves at once by replaying what the
  host hasn't used yet (`AIPlayer.foretell()`), so how a steered player moves must depend only on the `PlayerInput`
  and what a snapshot's `Seat` holds. `FrameInput.tackle_seen()` and `HighBall.press()` judge a guest's press by what
  was on their screen.
- **What a guest has to react to** is shown sooner by `input.lag`, which is the whole delay there and back: wind-ups, blocks,
  the ring before a shot (`AIPlayer.has_to_save()`), a penalty taker's turn (`PenaltyDuel`). Without it a guest's goalkeeper saved 1 shot
  in 10 that the same reactions stop 10 of at the host's. A person's shot has no wind-up to show sooner, so their dive counts from when they
  pressed (`_late_dive()`). Anything new that is timed needs the same.
- **Stopping.** Anybody can hold the match (`MatchBroadcast.hold()`), and it runs when nobody does.
- **In a shared career** the people in a match agree to it first. `Meetings` is where that stands, at the host's;
  `CareerManager.invite` is what the hub's `InvitePanel` shows. `play_match()` and `watch_match()` ask instead of starting when
  somebody in the match is at another computer. `MatchConfig.manager_peers` says whose computer changes which team:
  a guest's orders go to the host's `MatchSquad`, and come back with `take_data()`. The match runs at the host's if anybody
  there is in it, and otherwise at a guest's, with `CareerSession` passing on what is said. The week waits for it.
  In a Player Career anybody can sit it out (`Meeting.can_sit_out`), so it never needs everybody's yes. `_own_players_here()`
  is who the camera, the intro and `PlaceGuide` are for; `_own_player_seats()` is all of them, at every computer.
- **Coming back.** Somebody who left a career's match, or lost the connection to the career, is asked back
  (`MatchInvite.Kind.STILL_ON`) while it goes on. `CareerSession.bring_back()` sends them the match as it started, and
  `MatchBroadcast._bring_back()` what they missed. So anything new a guest keeps for itself, and that isn't in a snapshot, has
  to be sent there too (`HUD.as_it_is()`). In a quick match, joining again under the same name does it at once. Check with `tests/live_return_test_cli.gd`.
- **Whose seat.** `MatchPlayerSlot.peer` is the computer a seat is at. `MatchLine` is all the match knows of the
  network; `LiveSession` makes one for a match on its own, and `CareerSession` for one in a career. `systems/network/` must not name an autoload.

Check with `godot --headless --path . -s tests/live_match_test_cli.gd`, *without* `--fixed-fps`: it runs two copies of
the game in real time, over a connection made slow and lossy. `tests/live_career_test_cli.gd` and
`tests/live_player_career_test_cli.gd` do the same for careers, with three. `tests/live_keeper_test_cli.gd` is a guest in goal. Run them on their own, as a busy computer upsets their timing.

---

## Match feel & timing

The playable match (`scenes/match/`) is tuned for a few key feels. The relevant
tunables, with their home file:

- **Match length.** The clock counts a fixed game-minute span; the real:game
  ratio is `CLOCK_SPEED` in `match_scene.gd` (lower = longer real matches). Do
  not shorten the game clock to change match length — slow the ratio instead.
  A shot in the air when the time is up may finish (`_is_shot_in_air()`), and the half ends with it.
- **Scoring is accurate and slightly generous.** `_check_scoring()` sweeps the
  ball path between frames (interpolating where it crosses the goal line) so fast
  or just-landed shots can't slip through, with `SCORE_MARGIN` px of leeway
  past the post's centre, which is the drawn post's outer edge. Point vs goal is the
  interpolated arc height at the crossing vs `Ball.CROSSBAR_HEIGHT`; a shot that rolls in is
  a goal. Passes never score (the ball's `shooter` is cleared on release). Any other ball over
  the end line is dead, between the posts too. The preview gets its result from the same
  `Referee` call. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/goal_test_cli.gd`.
- **Two points.** A kick over the bar from on or outside the 40 m arc is worth two, but never from a 45.
  `Referee.is_outside_arc()` says where, `Ball.is_two` is set as the ball is struck, and the points of a score,
  a report or a season include both: `two_pointers` says how many there were. So count scores with `scores()`,
  never `goals + points`. `ShotRules` (`systems/match/shot_rules.gd`) holds how much every shot strays, and when the
  AI goes for two. It should stay worth about as much as working the ball in, for an average shooter: raise
  `TWO_EAGERNESS` for more of them, `FAR_ERROR` to make them harder. The rules follow the GAA's Official
  Guide for 2026.
- **Goals are solid to players.** `PitchGeometry.outside_goals()` keeps everyone out of the
  goal and net. In the match, move a player with `AIPlayer._slide()`, never `move_and_slide()`.
- **The keeper has to get there, and there is no luck in it.** `Goalkeeping` (`systems/match/goalkeeping.gd`) holds their
  position, reaction, dive and reach, for the played match and `MatchRunner`. What `reach()` gets to is always stopped and nothing
  else ever is, so the same shot always ends the same way. Never add a roll to a save, and never let a keeper go by where
  somebody is aiming: they halve the angle from the ball (`guard_spot()`). `meeting_point()` reads how a shot curls and drops, so a keeper
  in place is never lobbed, and one off their line can be. `GUARD_SPEED` is slow on purpose: a ball moved across the goal beats them.
  At a penalty an AI guesses a side as it is kicked (`guards_penalty`). A keeper's `tackling` is their hands (`SAVE_SKILL`). `REACTION`,
  `DIVE_SPEED` and `ARMS` are the difficulty settings for goals, `ShotRules.LOW_SHOT` how little a low shot strays, and `AIBrain.PLACING` how
  badly an AI places one, which doesn't touch a person's. An AI goes for goal only when `goal_chance()` says the keeper can be beaten from there, runs on
  for a better look if nobody is near, and otherwise takes the point (`finish()`). Before that they shot from angles a keeper always covers, and a
  team scored 0.8 goals a match. Tune goals in the played match, never in `MatchRunner`, where keepers and bodies differ: `KEEPER_MARGIN` there brings it into line. A square ball is only
  given from a set piece. A save is held (`smother()`), turned round the post for a 45, or spilled in front of goal, and the shooter is
  told why (`why_saved()`). Check with `godot --headless --fixed-fps 60 --path . -s tests/keeper_test_cli.gd`; add `-- map` to print what
  happens to shots from all over.
- **Dives are drawn slantwise.** Straight across the goal is straight away from the camera, where a dive hardly shows, so
  `AIPlayer.dive()` turns the figure to go out towards the play. The four `dive_*` animations are `Pose.roll` in `player_poses.py`.
- **Blocking a kick** is `BlockRules` (`systems/match/block_rules.gd`), for the played match and `MatchRunner`. Standing in the way
  stops nothing: arms up (`AIPlayer.block_time`) for `ACTIVE` seconds stop any kick that reaches them, and an AI's only randomness is
  its timing. For a person it is the `tackle` button, when they are in front of a charging kicker with no tackle on, and
  `block_left` is their ring. A kick can't be cut out as a pass within `PassCut.KICK_FREE_FROM` of the kicker either.
  `AIBrain.BRAVE_SHOT_CHANCE` is how often an AI close to goal goes low with somebody in the way. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/block_test_cli.gd`.
- **Teams react to the score.** `LateGame` (`systems/match/late_game.gd`) gives a team a stance in the last `FROM` minutes, from
  the score and the time left: chase, look for two-pointers, go for goals, or keep the ball when ahead. Only teams the computer
  runs do it (`MatchConfig.is_run_by_computer()`, `MatchSquad.reacts`), so never change a person's tactics there. It is decided
  when the ball is dead, laid over a copy of the tactics in use (`MatchSquad.tactics_now()`), and the HUD says so. `MatchRunner`
  needs to be told who reacts, and by default nobody does, so that `measure.gd` compares tactics alone. Measured over 220
  simulated finishes with a lead of 1 to 6 at 48 minutes, the leaders are caught 29% of the time, against 23% without. Keeping the ball
  must stay mild (`KEEP_FOR`): nobody should have to chase it for long. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/late_game_test_cli.gd`.
- **Quick tactics.** `QuickTactics` (`systems/match/quick_tactics.gd`) is attack, press or sit back, asked for by a person as they
  play (`match_scene._ask_team()`, `MatchSquad.ask_for()`) and laid over their team's tactics in `tactics_now()` until they ask again. Never
  for the computer, nor for somebody who plays as one player. The HUD tells only their own team. None may be the
  right answer all the time: measure `"quick 1"` to `"quick 3"` with `measure.gd`. The D-pad is for this, and doesn't move anybody. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/quick_tactics_test_cli.gd`.
- **Going for goal.** Within `POINT_RANGE` an AI carrier keeps their nerve for `AIBrain.SHOT_COMPOSURE` at every
  difficulty, with a person near too, and settles for longer (`SHOT_SETTLE`): no difficulty may shorten either there. Without that, anything that makes AI players release the ball
  sooner leaves them tapping over every chance of a goal. About four goals a match is usual, and 13 points a team.
- **Finishing an attack.** An AI with nobody but the keeper in front (`AIBrain.is_through()`) runs at goal, draws back on the way so that
  it strikes from about `BEST_LOOK`, and goes for goal `GOES_FOR_IT` of the time, times `Difficulty.ambition`; otherwise it takes the point.
  Any AI passes to somebody that would put through (`sets_up()`), pressed or not. They never stand still to shoot, as Cathal found that made
  them easy to tackle: `_way_to_strike()`, and across the arc for two. With a tackle coming they get a shot away early (`snatch_shot()`). Away from
  trouble a pass has to gain ground (`is_worth_passing()`), and against a team with a person in it they look sooner (`_wariness()`). That last is what
  All-Ireland gains most from. `LateGame` has a team that only needs a point take it (`wants_point`). `MatchRunner` mirrors all of it. Running across
  the goal beats a keeper nearly every time, so `PLACING` is what keeps goals down. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/attack_test_cli.gd`.
- **Players who stand out.** `PlayerFactory.give_standout()` makes most players better at one thing and worse at another
  for the same rating, and `give_side()` does it for the made-up sides of Quick Play, which all have the same players in
  other places. `PlayerStyle` (`systems/match/player_style.gd`) says what somebody is known for, always worked out and
  never stored; `StyleBadge` draws it over the person's player and whoever has the ball. Strength is how somebody is built
  (`strength_of()`): it counts in tackles through `Referee.tackle_speed()`, `tackle_contest()` and `stay_up_chance()`, and
  costs a little in a dash. Passing and shooting move the end of the green (`KickPower.risky_from()`). A difference has to
  be big enough to feel: under about 5% of anybody's speed nobody can tell. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/player_style_test_cli.gd`, which prints how big each one is.
- **The kick pass is the longest kick.** A person's `shoot` and `goal` buttons are a kick pass wherever no shot is on
  (`AIPlayer._is_long_kick()`: over `LINE_UP_RANGE` from the end line, or a kickout), so a shot is never the better way to send the
  ball far. It is decided afresh each step, so running into range turns it into a shot. Green reaches 575 px, which is also
  `AIBrain.LONGEST_PASS`, and above `BallPhysics.KICK_PASS_LOFT_FROM` it is hoisted, up to 1000 px. Computer teams' long kickouts still have a
  shot's flight, which is much like that.
- **Kicks are charged, hand passes are not.** `KickPower` (`systems/match/kick_power.gd`) holds
  the fill time, the stages of the power bar and the aim error past the green, for shots, kick
  passes, the HUD bar and the preview alike. `ShotRules` has a shot's own difficulty. While
  a carrier charges (`AIPlayer.is_charging_kick()`), tackles come `TackleRules.CHARGING_RATE`
  times quicker, for both sides; a hand pass never triggers it. The AI charges its kicks for as
  long as a person would, and with an opponent close it favours a hand pass
  (`AIBrain.CROWDED_KICK_COST`). A person's hand pass is weighted to a team-mate in line. Check
  with `godot --headless --fixed-fps 60 --path . -s tests/kick_test_cli.gd`.
- **Shots.** `ShotRules` (`systems/match/shot_rules.gd`) holds how far a shot strays and how it curls, for the played
  match, the preview and `MatchRunner`. Running across the aim curls it: to the kicker's right is the right foot,
  judged against `PlayerData.foot`. `Ball.curl` is the push that bends it, so use `Ball.drift()` and not `wind` to say
  where a ball in the air is going. Out wide a strong-foot curler must stay the best shot, and a weak-foot one the
  worst. While a person holds a shot in range (`AIPlayer.is_lining_up()`) their run is kept and the stick moves
  `_aim_y`; both follow from the input alone, so that a guest's computer can foretell them. `ShotPace` slows the
  match a little for everybody by making each step shorter, never by running fewer of them: so anything that is a
  chance per step has to be multiplied by `pace`.
- **Off-ball attack.** `TeamPlanner` (`systems/match/team_planner.gd`) holds forwards
  wide and outside `INSIDE_HOLD_DEPTH` / `HALF_HOLD_DEPTH`, which keeps their markers
  out of the goalmouth. They take turns to run (`PlayerBrief.run_slot`, `RUN_TIME`), timed from the
  possession clock. `TacticsData.runner_count` sets how often runs start and
  `directness` how many go in behind. The played match and `MatchRunner` share it.
- **One-twos and called runs.** `LinkPlay` (`systems/match/link_play.gd`) holds where the runner goes and whether
  the ball is on, for people, the AI and `MatchRunner`; each player's `link` is the run they are on. A person asks for
  the return by dashing while their hand pass is in the air (`match_scene._ask_for_return()`), and keeps the passer
  until it comes back or `ASKED_TIME` is up (`_is_awaited()`). `AIPlayer.send_runner()` is the `switch_player` button with
  the ball. A return must never start another one-two between AIs. `TacticsData.link_play` is how often a team does either,
  0 for never, so `measure.gd -- 48 0 "set link_play 0"` plays it against a team without. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/link_play_test_cli.gd`.
- **Working it short.** AI teams hand pass or kick low by choice. `AIBrain.KICK_COST_PER_PX` and `LONG_KICK_*` keep the kicks that go
  high, for a fight in the air, to receivers in space or a carrier with no way out: about 20 a match for both teams,
  against about 110 hand passes. They were a third of all passes before.
- **Looking again.** An AI that has charged a kick pass looks again before it lets go (`_look_again()`, in `AIPlayer` and
  `MatchRunner`): if a defender can now cut it out, it finds somebody else or keeps the ball, unless a tackler is within
  `AIBrain.LAST_RESORT_RANGE`. That is worth about 3 points a match, and lowering the range is worth more, but it takes away the
  interceptions: at 45 there are still two for each tackle. `Difficulty.haste` makes it rarer
  on Easy and All-Ireland, where it otherwise leaves a person tackling more than intercepting.
- **Formations.** `Formation` (`systems/match/formation.gd`) turns both teams' tactics into a
  `PlayerBrief` for each place: home spots, line, duty, opponent and turn to run. A line follows
  from where a place is, never from the jersey, so any shape works; don't test jersey numbers to
  decide what a player does. A brief for the traditional formation must play exactly as it always
  has. The presets and duties were measured over 48 matches each against the default: keep any new
  one within about 4 points a match. See who is left free first: leaving a centre half forward unmarked
  cost All-out attack seven. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/formation_test_cli.gd`.
- **Pace and space.** The pitch is 166 m long (13 px/m), over the 145 m the rules allow, as Cathal asked twice for it
  longer. `HALF_LENGTH` is the one number: write anything near a goal as a distance from it, never as an x. Formations are written
  for `Formation.DRAWN_HALF` and saved so, and `on_pitch()` fits them. A longer pitch means fewer scores: 900 to 990 px took
  about 2 points a team off a simulated match, and 1080 another one. To make it feel bigger or smaller otherwise, change the players: `SPRITE_HEIGHT`, `PLAYER_RADIUS`, the
  speeds in `ai_player.gd` and the camera zoom in `MatchScene.tscn`. Change `STRIDE` in
  `player_animator.gd` with the run speed. To change ball speed without changing kick
  range, follow the note at the top of `ball_physics.gd`.
- **Time on the ball.** Defenders hold off a new carrier (`TacticsData.press_patience`,
  `contain_distance`) and mark loosely away from the ball (`mark_goalside_far`), but close
  up near their own goal (`AIBrain.danger`). `composure` is how long an AI carrier stays
  under pressure before passing, and `press_trigger_distance` how near a tackler comes before
  that starts. AI kicks take time to charge, so a longer distance is what beats a tackle; turning
  their back or refusing to kick under pressure made AI carriers easier to tackle. These are the
  main difficulty settings.
- **Difficulty** is `Difficulty` (`systems/match/difficulty.gd`): multipliers on the settings
  above and on the AI's tackle, block and keeper timings, one for each team (`AIPlayer.difficulty`). The chosen level is
  for the other side: with people on one team only, their team-mates play at Normal (`MatchConfig.level_of()`), as sharing
  it made All-Ireland the easiest level to win. Use the difficulty of whoever acts, never one for the match.
  Normal is all 1.0, so tune the game itself first and the other levels follow. It must never
  change speed, skill or odds. It reaches the match in `MatchConfig.difficulty`, which
  `GameManager.start_match()` fills in, and doesn't affect simulated matches.
  A scripted person who looks before passing and takes 0.3 s to react scores about 13, 7, 6 and 6 points a half from Easy to
  All-Ireland, and the computer 0.5, 2.5, 4 and 5.5, over 24 halves or more each. A half's margin varies by about 3, so compare
  levels over at least 24, and check a choice on other seeds than it was made on. How well the script passes matters more than
  any setting: a careless one lost 22 passes a half on Normal against 16, and made Easy look the hardest.
- **Neither side goes first.** Anything both teams can contest, such as a loose ball, is
  decided once in `match_scene.gd` (`_resolve_pickups()`: nearest player wins, dead heats
  are a seeded coin flip), never in each player's own `_physics_process`, where scene-tree
  order would pick the winner. Player bodies use floating motion mode; the default is for
  side-on games and treats up and down differently.
- **Tackling is real time.** `TackleRules` (`systems/match/tackle_rules.gd`) holds the
  reach, the ring's timing and the AI wind-up, for tackles involving a person;
  reach and lunge speed scale with the `AIPlayer` constants. Pressing before the ring is
  full must never pay off, and an AI fills a slower ring (`AI_FILL_TIME_*`) to tackle a person. Timing runs smoothly from the `*_AHEAD` to the
  `*_BEHIND` values by `difficulty()` of the angle past `IN_FRONT_DEGREES`, which is wide because an AI swerves round whoever stands in its way; past `LOOSE_ONLY_DEGREES` a tackle only knocks the ball loose. A ball
  knocked loose must stay a race: `SPILL_SPEED`, `SKID_TIME` (nobody can gather it) and
  `OFF_BALANCE_TIME` (the tackler) apply to every tackle, simulator included. The ring starts at
  `fill_range()`, out of reach, so that it is full as a carrier running at you arrives. `match_scene.gd` resolves them. AI-on-AI tackles use
  the odds in `Referee`, shared with `MatchRunner`. An AI tackling a person must always show
  its wind-up first. **White is a promise**, as Cathal found tackles inconsistent: what it offers is settled as it comes on
  (`_ring_degrees`), it lasts longer than a reaction (`WHITE_LEAST`), and the carrier `is_caught`: no dash or pass, and only a shot
  already begun gets away. Gold always means a loose ball, late or from behind. So an AI escapes only while the ring fills, `AI_NOTICE_TIME`
  after it starts (`_ai_breaks()`): with a dash, which people see at its feet (`shows_dash`), or a hand pass. An AI's tackle on a person has no dice
  either (`ai_chance()`): it goes by the angle, and only a dash, pass or shot beats it. Before this the carrier dashed out of half of all whites
  0.08 s after they came on. Never add luck to a tackle with a person in it. That made the
  game about 3 points a half easier for a scripted person, so AI carriers look to pass sooner with a person near (`AIBrain.PERSON_*`) and go for their own tackles sooner
  (`AI_EAGERNESS`, and sooner still where `Difficulty.tackle_time` is short). After: +2.1 a half on Normal (0.9 before) and -0.7 on All-Ireland (-0.5), each about 1.5 either way. One who kicks long
  does better on All-Ireland (+3), so measure with `LONG=1` too. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/tackle_test_cli.gd`.
- **Shielding.** `ShieldRules` (`systems/match/shield_rules.gd`) is a person holding `jockey` with the ball: they turn their back on the
  nearest opponent, and no tackle from behind lands (`AIPlayer.holds_off()`), with no luck in it. "Behind" is
  `TackleRules.LOOSE_ONLY_DEGREES`, which is also the arc that is drawn, so keep them the same. What stops it lasting is stamina, shared with the dash; a
  second defender who comes round to the front (`SECOND_MAN_AFTER`, in `_pressure_cover_target()`); and that a kick can't be charged. A white
  already showing to a person stays good. Not to be confused with `is_shielded()`, which is the moment after a dash. Only people do it, so
  `MatchRunner` has none of it. The nearest team-mate comes for a hand pass (`match_scene._assign_helper()`, `help_spot()`); without that nobody was ever
  free, and waiting in it lost the ball ten times a half. It should save the ball and not win matches: a scripted person who shields when there is no pass on,
  and passes as soon as there is, was tackled 0.3 times a half on Normal and 2.1 on All-Ireland, against 3.3 and 7.3 without, for about the same margin
  (5.5 against 5.7, and 1.5 against 2.6, over 12 to 20 halves each, error about 0.8). One who shielded whenever anybody was near did 5 worse. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/shield_test_cli.gd`.
- **Sending a team-mate to press.** `TeamPress` (`systems/match/team_press.gd`) is who goes, how fast and what it costs, while a person
  holds `team_press`; the match scene has one for each team. They become the ball chaser with `AIPlayer.is_sent_to_press`, which only
  takes away the standing off: their tackles have the same odds as any. It must cost something, or people would hold it all the
  time: the marked man is free, and the team's `breath` lasts about three seconds. A scripted person, over 24 halves
  each way on All-Ireland, lost by 1.0 a half without it. Holding it all the time won by 0.5 (1.4 before there was breath), and only near their own
  goal by 0.6, with half the pressing; the error is about 0.9 on each. Only people do it, so `MatchRunner` has none of it. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/team_press_test_cli.gd`.
- **Cutting out passes.** `PassCut` (`systems/match/pass_cut.gd`) is how a flat pass, one too low to be
  a `HighBall`, is intercepted in the air, for the played match and `MatchRunner`. It is all position,
  with no press and no odds. AI defenders step into passes they can reach (`READ_TIME`), and AI
  passers avoid ones that could be cut out unless a tackler forces them (`EXPECTED_READ`,
  `AIBrain.should_wait_to_pass()`). `Difficulty.pass_reading` scales both. Interceptions should
  outnumber tackles, about 58 to 11 a match between AI teams, and 15 to 14 a half for a person's team on Normal: `Referee.AI_TACKLE_CHANCE` and `READ_TIME` set the first, so
  move them together, or attacks end sooner and scores drop. An AI about to be tackled with no good pass on throws a
  hand pass in hope (`AIBrain.hurried_pass_score()`), which is what lets people win the ball without a tackle. When
  `DECISION_DELAY` changes, change `SHOT_SETTLE` the other way, or goals go. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/pass_cut_test_cli.gd`.
- **High balls.** `HighBall` (`systems/match/high_ball.gd`) is the contest for a ball kicked above
  `MIN_PEAK`, for the played match and `MatchRunner`: the press windows, what position is worth, and
  when an AI jumps. One press each, and no odds: the only randomness is the AI's timing error
  (`AI_SPREAD`, scaled by `Difficulty.catch_timing`). People have to be able to tell why they won or lost, so the
  rules are three: a `PERFECT` press (green) beats any other, two of them go to the better placed, and otherwise the better timing wins from
  anywhere. Position used to be added to timing, and a near-perfect press lost a third of the time from a metre further away. `favourite()` colours the arrows
  on the grass, and `why_lost()` has the words, which only the losers' screens show (`HUD.show_event_to()`). Each player has a `moment()` of their own, from where they
  stand and `reach_of()` them (`LookData.height` and `PlayerData.jump`), and `PlayerVisual` draws it as a ring
  closing on them; `KickPreview` marks the landing spot with arrows. The white must last over 0.3 s, or nobody
  can react to it. Catch is the `tackle` action and punch is
  `pass`, which do nothing else while nobody has the ball. An AI goes up for a ball kicked to an opponent nearer
  to it if it can be there with `CONTEST_SPARE` to spare (`goes_up()`, decided once, as it is kicked), and otherwise holds off. That is what makes
  long passes a contest: about 8 a match from open play between AI teams, and 26 with kickouts. It costs them a point or so each, and 0.3 instead of 0.5 costs more.
  Kickouts dropping short of midfield are left to a free receiver: contesting those too cost a scripted person three quarters of their points. A clean catch leaves
  opponents who went up `BEATEN_TIME` behind. Anything that says who may play the ball must let both teams press at the same time (`_is_kept_off_kickout()`). `match_scene.gd` hands a person the
  player who can reach the ball, who runs onto it until steered, and switching player goes by where it lands.
  Check with `godot --headless --fixed-fps 60 --path . -s tests/high_ball_test_cli.gd`.
- **Weight in contact.** `MatchImpacts` (`scenes/match/match_impacts.gd`) is what is seen and felt when players meet:
  they are rocked (`PlayerVisual.rock()`) or stagger, `TurfBurst` flies up, and controllers rumble. `FEELS` has the
  amounts for each kind. Call `strike()` for a new kind of contact; shoulders and falls are spotted by `watch()`. It only shows
  things: bodies never move for it, its chance is its own, and play is never slowed. Whose controller shakes is
  `match_scene._on_impact_felt()`. The staggers are `stagger()` in `player_poses.py`. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/impact_test_cli.gd`, which plays a minute with and without it.
- **Fouls.** A foul knocks the carrier over, or they ride it and keep the ball
  (`Referee.STAY_UP_CHANCE`). `FoulAdvantage` (`systems/match/foul_advantage.gd`) then rules:
  play on only if the fouled team has the ball, called back for the free if they lose it
  within `ADVANTAGE_TIME`. A whistle goes through `_blow_whistle()` and the `WHISTLE` play
  state, so the signal is seen before the set piece. Fouls are rare on purpose; the odds are
  `AI_FOUL_*` in `Referee`. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/foul_test_cli.gd`.
- **Cards.** `Discipline` (`systems/match/discipline.gd`) says which foul gets which card: yellow for one from behind, black for one
  that stops somebody clean through, now and then a straight red, and red for any second card. A black card is ten minutes of
  match clock in the sin bin; after a red the team stays a player short. Measured over 48 simulated matches between AI teams: about
  1.3 fouls, 0.6 yellow, 0.6 black and 0.1 red a match for both together. The training ground and the guided first match have none.
- **Who is on.** `MatchSquad` decides (`away`, `hurt`, `book()`, `make_changes()`), when the ball is dead and never sooner: a forward
  drops back for a missing defender, and goal is never empty. In the match scene `_team_a` and `_team_b` are who is on the pitch now, and
  `_everyone` always the fifteen places of each, so index by jersey only in `_everyone`, and use `_all_thirty()` for anything a guest
  is sent by place. In `MatchRunner` they are `MatchState.roster()` and `line_up()`. Somebody off has `is_off` set. A team with a free
  player sends them forward (`Formation._set_free()`): without that, playing a whole match one short cost nothing, and with it about 3 points.
- **Injuries** come from `SquadLife.match_injury_chance()`, rolled by `MatchSquad.draw_luck()` as a match starts, with random numbers of
  its own. Play never stops for one: the player limps on (`HURT_ABILITY`) until the ball is dead, and then somebody comes on, even
  when a person makes their own changes. Exhibition sides have six made-up substitutes for it. After the match the career uses that injury.
- **Bans.** A straight red costs the next match (`PlayerData.ban`, served in `SquadLife`), whichever team it is with: a banned
  player is still called up for the World Series, and only misses the first match there. Ask `SquadLife.is_available()` whether
  somebody can play, never `injury_weeks`, and say why not with `PlayerWords.out_text()`. Check cards, injuries and bans with
  `godot --headless --fixed-fps 60 --path . -s tests/discipline_test_cli.gd`.
- **The referee on the pitch** is `MatchOfficial` (`scenes/match/match_official.gd`):
  presentation only, no physics body, and nothing in the match may read it. `Referee` is the
  rules. Their animations are the `ref_*` sheets.
- **Dash and stamina.** `DashRules` (`systems/match/dash_rules.gd`) holds the numbers for people,
  the AI and `MatchRunner`. A dash needs a whole block of the bar, as Cathal asked: weaker dashes on
  part of one made the bar look wrong. Only dashing and shielding use stamina, and it refills all the rest of the time, for everybody,
  on the ground or waiting for a free too. Team-mates dash by themselves, but that never counts against a person who takes them over
  (`AIPlayer._rested`), and nobody dashes by themselves while a person has them. The bar is drawn at the player's feet (`PlayerVisual`), nowhere else.
  Check with `godot --headless --fixed-fps 60 --path . -s tests/dash_test_cli.gd`.
- **Carry steps.** `STEP_DISTANCE` in `ai_player.gd` controls how fast the carry
  step counter fills (lower = fills faster, forcing a solo/bounce sooner). All four of
  `MAX_STEPS` are allowed and the next is the foul (`is_over_carrying()`), about 1.9 s of running.
  `steps_covered()` says what counts: not jogging, the first `STEP_GRACE` seconds, or charging a kick. `_hop_or_solo()` takes turns, for people, the AI and `MatchRunner` alike.
- **Set pieces & kickouts.** No countdown for a human taker — the set piece arms
  immediately. The AI waits `AI_SET_PIECE_DELAY` (`match_scene.gd`) before kicking
  so the player gets a beat to react.
- **The crosshair.** A person's kick pass from a free, 45, sideline ball or kickout is a `PlacedKick` (`systems/match/placed_kick.gd`), as Cathal
  asked for, like a corner in FIFA: `AIPlayer.crosshair` is where they want it, and the kick reaches `REACH_SPEED` farther each second until they let
  go, past the crosshair too. Within `FORGIVES` of it counts as on it. It allows for the wind, and keeps the stages of `KickPower`. Shots, penalties and open play
  have none of it, which is also how they asked for it. It stays put while a button is held, and follows from the input alone, so that guests see it at once
  (`Seat.crosshair` puts them right). Ask `is_placing_kick()` and `crosshair_shown()`. `RestartRuns.aimed_at()` picks the runner nearest to it first, by where
  they are or would run to. Check with `tests/restart_test_cli.gd`.
- **Off the ground.** Kickouts, 45s and penalties are (`match_scene.OFF_THE_GROUND`), and frees and sideline balls are from the hands.
  `Ball.on_ground` says so until the kick: no hand pass, and the taker is *drawn* behind the ball (`PlayerVisual._stand_to_ball()`),
  though they and the ball are at the same spot for every rule. It goes to replays and guests in the packed pose (`ball_is_down`).
  At a penalty `_clear_for_penalty()` keeps everybody outside the 20 m line and the D (`Referee.clear_of_penalty()`), with the
  goalkeeper on the line. `MatchRunner` does the same.
- **Penalties head-on.** `PenaltyView` (`scenes/match/penalty_view.gd`) is a picture laid over the match while there is a penalty, in a
  match, a shoot-out or a drill: `HeadOn` says where things are in it and `PenaltyGround` paints the ground. It only shows what is
  happening on the flat pitch, and decides nothing. While it is open `PlayerInput.head_on` turns the stick and the mouse, so that left on screen is
  left; everything after that, and what guests send, is flat as ever. So never turn a direction anywhere else. A stick moves the aim
  along the goal line (`AIPlayer.aims_at_goal`). Somebody whose team gives a penalty away goes in goal for it, with a `PenaltyDuel` as in a
  shoot-out, but nobody whose seat is tied to an outfield player does. `_look_from_behind()` opens it and `_end_penalty()` closes it, as
  soon as play goes on. Something new to see at a penalty has to be drawn there too. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/penalty_test_cli.gd`.
- **Runs at restarts.** `RestartRuns` (`systems/match/restart_runs.gd`) moves both teams while a
  kickout or free is taken, for the played match and `MatchRunner`. The runs are data: lists of
  `RestartRun` (who, where from and to, when) in `TacticsData.kickout_runs` and `free_runs`,
  empty for the standard ones, and edited on the tactics screen. For the computer, runs repeat until the kick. A person's are held:
  everybody waits in place until `switch_player` sends the one aimed at (`call_run()`, shown by `_run_guide`) or, held, all of them (`call_runs()`), but for the short options. The standard free runs depend on where
  the free is (`RestartRuns.where_is()`), measured from the goal, so they fit any size of pitch. Each
  runner is followed by their usual opponent. Kickouts must stay a contest: about two in three
  are kept, set by `TacticsData.long_kickouts` and `KICKOUT_OPEN` in `AIBrain`. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/restart_test_cli.gd`.
- **Throw-in and advanced mark.** `ThrowIn` (`systems/match/throw_in.gd`) starts each half as a `HighBall` between two
  players, with everyone held in place (`_throwing_in`) until it is won. Letting them move sets bodies bumping, which
  the physics engine doesn't repeat exactly. `AdvancedMark` watches each kick for a mark near goal; an AI always takes the point.
- **Three in each half.** `HalfwayRule` (`systems/match/halfway_rule.gd`) gives AI players a `half_order`, so that their
  team keeps three outfielders in each half whatever a person does. It only bends `_off_ball_target()`, and nobody is
  ever penalised. The usual formation never needs it.
- **Solo and go.** `SoloAndGo` (`systems/match/solo_and_go.gd`) says which frees can be played to yourself and when an
  AI does. The taker keeps the ball and the match goes live; the opposition's usual 13 m is the head start.
- **Kickouts** follow `KickoutRules` (`systems/match/kickout_rules.gd`): from the 20 m line, and out of the arc before
  the kicker's team plays it. `Ball.kickout_team` is whose it is until then, and `AIPlayer.can_pick_up()` keeps them off
  it. A person can't break the rule by mistake: `least_power()` is the shortest they can kick, a tap included.
  `RestartRuns` ends every kickout run outside the arc, whatever a team's own runs say.
- **Player animation.** `PlayerAnimator` picks the frame by watching `AIPlayer`, and
  must never write to it. `PlayerFrames` holds the sheet layout (48 px pixel-art frames, 8
  frames, 8 directions, three builds, separate kit and hair layers), so new art that keeps
  the layout needs no code. Draw pixel art through `MatchSprites.pixel_art_material()`, which
  keeps it crisp at any scale; the art style Cathal chose is pixel art. `SPRITE_HEIGHT` in
  `player_visual.gd` sets the player size. To re-render the sheets: `pip install bpy`, then
  `python tools/sprites/render_player.py [animation ...]`.
- **Looks and kits.** Draw anyone on the pitch with a `PlayerFigure`, never from the sheets
  directly: it colours them through `player_figure.gdshader` and draws the ball while it is
  held (not `ball.gd`). `LookData` is a player's hair, skin and build, `KitData` a jersey;
  both are saved on `PlayerData` and `ClubData`. `Appearance.assign(club, rng)` fills them in
  when a career makes a club, and leaves alone what is already set. `KitRules.choose()` says
  who wears what in a match, HUD team colours included, so never hard-code a team as blue or
  red. It compares whole outfits, shorts and socks too; `OUTFIT_CLASH` is how different two teams
  must look. Counties keep their traditional colours in invented designs: no real crests, sponsors or
  jerseys. Check with
  `godot --headless --path . -s tests/looks_test_cli.gd`.
- **Pixel-art scenery.** The pitch, goals (`goal_art.gd`) and stands (`crowd.gd`) are
  drawn by code from `PitchGeometry` and `PitchProjection`, once at load, into a
  `PixelLayer`, which gives them the same pixel size as the players. So changing the pitch
  size, the projection or `SPRITE_HEIGHT` needs no new art. Spectators are one MultiMesh
  animated on the GPU; `cheer(team, is_goal)` makes one side's support jump.
- **Grounds and occasions.** `Occasions` (`systems/match/occasions.gd`) works out a `MatchOccasion` for a
  match: the ground, how full it is, whether it is a final. It reaches the match in `MatchConfig.occasion` and is
  for show only: nothing in a match may be decided by it, and its rolls have a generator of their own. `GroundPlan`
  lays out each size of ground as data, `crowd.gd` builds it and `GroundOutside` paints what lies beyond. The
  stands are empty until `crowd.dress()` is called. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/occasion_test_cli.gd`.
- **Wear.** `PitchWear` (`scenes/match/pitch_wear.gd`) counts where players are seen to run, and `pitch.gd` paints the grass
  again with it every few seconds, a slice at a time, so guests need nothing sent. For show only. Lines are painted
  over it, and bare ground (`C_DRY`, `C_MUD`) must stay light enough for shadows and kits to show. `TO_BARE` is how much
  running it takes. It is measured to be half worn on the busiest twentieth of the pitch by full time.
- **Between steps.** Screens show more pictures than the match has steps, so players, the ball and the referee are drawn on the
  way from one step to the next by `StepMotion`. Anything drawn with them each frame (camera, preview, guides) must use
  `drawn_spot()` or `Ball.drawn_at()`, not `global_position`, or it judders beside them. No rule may ask for either.
- **No stutter.** Nothing may be loaded or first drawn in the middle of play: `PlayerFrames.load_all()` loads every sheet as a
  match opens, and `FirstUse` draws one of each kind of thing, out of sight. Something with a new shader or style needs a
  line there. Spread anything big over frames (`PixelLayer.repaint_in_slices()`). Check with
  `godot --headless --fixed-fps 60 --path . -s tests/smooth_test_cli.gd`.
- **Breaks.** `MatchCeremony` is all that is seen while there is no play: `BreakBoard`, both teams walking off, huddles
  and celebrations, with a parade before a final and a cup after it. The players of the match stay put, hidden, while `PitchActor`s stand in, so
  nothing there can change the match. How long a break lasts is `match_scene._hold_break()`, in steps. Everything it
  shows is a cue for guests. Check with `godot --headless --fixed-fps 60 --path . -s tests/break_test_cli.gd`.
- **Weather.** `WeatherRules` picks it by country and month, and `MatchWeather` shows it: the light on the grass and
  stands, shadows (`CastShadow`), rain, fog, frost, floodlights and their sounds. It changes only how a match looks and
  sounds. Never tint the players, ball or goals, and keep whatever is drawn over them thin. The wind that moves the
  ball is the match's own (`_setup_wind()`).
- **What the camera shows.** `PlayView` (`scenes/match/play_view.gd`) says how close, and `BroadcastCamera.frame()` does it: closer near
  the goals, back out for kickouts and long balls. Whatever people need to see is a point that has to fit: if it can't, the
  view stays as usual. It is less close while a person has the ball (`ON_BALL`), so they see who is free. Zooms are times
  `usual_zoom()`, which a Player Career sets. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/view_test_cli.gd`.
- **After a goal.** `match_scene._celebrate_goal()` puts up the `GoalBanner`, `MatchCeremony.show_goal()` has the scorer run off, and
  `GoalReplay` shows it again, close up and slowly. It takes about six seconds, and the `pass` button skips it: keep it that
  short. None of it may change the match, so `finish()` puts everybody back where they were. The net (`NetShake`) goes only
  by where the ball is drawn, so replays and guests need nothing sent. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/goal_moment_test_cli.gd`.
- **Kick preview.** `KickForecast` (`systems/match/kick_forecast.gd`) steps the ball ahead
  with `BallPhysics`, and `KickPreview` (`scenes/match/kick_preview.gd`) draws it. The kick
  comes from `AIPlayer.next_kick()`, so a new or changed human kick must go through it.
  Width and distance are a cone on the grass, and height is the dots in the air: across the goal and up are almost the same
  way on screen, so never mark both in one place. The aim error is even across it, so the share of a shot's cone that isn't red is its chance.
  Neither holds ball numbers, so retuning `BallPhysics` needs no change here. Turn a mouse
  position into a spot on the pitch with `PitchProjection.unproject()`.
- **Drawing order.** Depth in the broadcast view is the flat `y`, so the players, referee,
  ball and goals all y-sort at `z_index` 0. `goals.gd` cuts each goal into parts that sort
  separately; the posts sort exactly at the edge of a score (`GoalArt.POST_DEPTH`), so a ball
  drawn inside both posts is a score and one drawn outside is not. Don't give any of them
  another `z_index`.
- **Sound.** `MatchAudio` is everything on the pitch and `CrowdAudio` everything in the stands;
  both only listen, and nothing in the match may depend on them. The ball reports what happened
  to it through `Ball.heard`; `match_scene.gd` calls `_audio.play()` and `_crowd_audio.react_*()`
  for the rest. The mix is the `LEVELS` tables in those two scripts and `ui_audio.gd`. The buses,
  `Effects` and `Crowd` in `default_bus_layout.tres`, stay at 0 dB for a settings screen to turn
  down. Buttons get their menu sounds from `UiAudio` without any code; screens that read keys
  themselves call `UiAudio.play()`. To change a sound, edit `tools/audio/make_sounds.py`, run it
  and then `measure.py`. To measure a whole match, record one with Godot's `--write-movie` and
  give its sound to `measure.py`. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/sound_test_cli.gd`.
- **A crowd that follows the match.** `CrowdMood` (`systems/match/crowd_mood.gd`) says how much hangs on the next score
  (`stakes`) and what the day means (`passion`, for derbies and finals), and `CrowdAudio` does the rest: play far from
  goal late in a close match is watched in a hush, a shot in near silence, and each side cheers or groans for its own.
  Say whose side something went for in a new `react_*()`, and add it to `MatchBroadcast.CUES`. `Crowd.stir()` gets some
  of them to their feet. All for show: nothing in a match may ask about it.
- **Commentary.** `Commentary` (`systems/match/commentary.gd`) is told what happens by the match scene and picks the most interesting
  thing that is true of it; `CommentaryLines` is all the words, as data, so add a row there. A line must be true whenever its moment comes
  up, under 80 letters, and never say he or she. `CommentaryBar` shows one at a time and leaves out small ones when it is busy: about
  four a minute is meant. It has random numbers of its own, `HUD.say()` is a cue for guests, and each computer has its own
  setting (`GameSettings.commentary`). The training ground and the guided first match have none. Check with
  `godot --headless --fixed-fps 60 --path . -s tests/commentary_test_cli.gd`; add `-- lines 11` to read what is said in a whole match.
- **Visual reads.** The crossbar is drawn in a warm colour (`goal_art.gd`); the ball
  gains a ring when it's above crossbar height (`ball.gd`).

---

## Running

Open the folder in Godot 4.6+. Main scene is `ui/main_menu/main_menu.tscn`.
The menu routes to Quick Play / Manager Career / Player Career / Settings.

The project opens in a resizable 1280×720 window (`display/window/size/*_override` in
`project.godot`); the canvas is still laid out at 1920×1080 and scaled.

**Packaging for Windows.** `python tools/package/package_windows.py [folder]` makes a zip that runs without Godot, from
the last commit, on any system with Godot and its export templates. Computers only play together when `config/version`
in `project.godot` is the same (`GameVersion`), so raise it before giving out a new package. It is on the main menu with the commit it
was built from. A packaged game has no source files or `tests/`: find resources with `ResourceLoader`, never `DirAccess`,
and add a plain data file the game reads to `include_filter` in `tools/package/windows_preset.cfg`.

**Checking the match simulator.** Press **F9** on the main menu, or run
`godot --headless --path . -s tests/sim_smoke_test_cli.gd`. A simulated match takes
seconds, so never loop `MatchEngine.simulate()` inside a frame: use
`MatchRunner.begin()` / `step()` / `result()` to spread it out.
