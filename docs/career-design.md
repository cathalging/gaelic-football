# Career modes: design and build order

What the career modes are meant to become, and in what order to build them. Cathal's vision
(2026-12-26): a manager mode in the spirit of Football Manager, where any match can be played
by hand, and in the end multiplayer for manager and player careers. They chose **Pro World**
to be built first and gave creative liberties, so everything here that isn't marked *Decided*
is a proposal that Cathal may change.

How the code works today is in `CLAUDE.md`. This file is for what comes next. When a step is
finished, update its status here and move the how-it-works notes to `CLAUDE.md`.

## Two modes, one engine

| | **Pro World** (first) | **Club and County** (later) |
|---|---|---|
| World | Invented professional clubs in several countries | The 32 counties and, later, invented clubs in each |
| Players | Contracts, wages, transfers | Amateurs who belong to a place, no transfers |
| Getting better | Buy, scout, bring youth through | Develop the panel you have |
| Tension | Money and squad building | Sharing players between club and county |
| Season | League, World Club Cup | League, provincials, All-Ireland series |

They share `Career`, `ClubData`, `PlayerData`, `FixtureData`, the match, the simulators, the
hub, kits, looks and tactics. `Career.world` says which one a save is. A rule that differs
between them goes in a function in `systems/career/`, never in a screen. The county career that
exists today keeps working throughout.

*Decided:* Pro World comes first. All players and clubs are made up: no real clubs, people,
crests or sponsors.

## Principles that keep multiplayer possible

1. **A decision is an instruction.** Everything a manager does is a `ManagerDecision`: a kind,
   the club it is for, and a few numbers or short strings. `DecisionRules.apply(career,
   decision)` checks it and carries it out. Screens never change a career. Later a client
   sends the same instruction to a host, which applies it and passes it on. Refer to
   players and clubs by `id` in decisions, never by reference or list position.
2. **The same seed gives the same world.** Everything random comes from a generator seeded with
   `hash([career_seed, season, week, purpose])`. Give each new system its own purpose string, so
   adding one never changes what another rolls.
3. **The week is the unit of time.** Everyone's decisions for a week are made, then the week is
   completed in one step. In multiplayer that is the moment to wait for everyone to be ready.
4. **Work it out, don't store it.** Tables, player values and ratings are calculated from the
   data, so they can't disagree with it.
5. **Saves have a version.** `CareerStore.VERSION` goes up when old saves need changing, and
   `CareerUpgrade` brings an old career up to date one version at a time. A new field with a
   sensible default needs neither. Never rename or remove a saved field or class.
6. **A result is a result.** Played, watched and simulated matches report the same dictionary.

## Pro World

### Leagues

Seven leagues of ten clubs. Everyone plays everyone home and away, 18 rounds.
Two up and two down between the divisions of a country. The top of the table is champion.

| Country | Leagues | Rough club strength |
|---|---|---|
| Ireland | Premier Division, First Division | 62–78, 48–60 |
| Britain | Premier Division, First Division | 55–68, 42–54 |
| North America | one league | 52–68 |
| Australia | one league | 52–66 |
| Europe | one league | 48–62 |

After the league, the **World Club Cup**: eight clubs, three knockout weeks. The five top-league
champions qualify, with the runners-up of Ireland, Britain and North America. It is seeded, and
a level match goes to the higher seed. (The county championship has extra time, penalties and replays.)

### Clubs and players

- A club has an id, name, short name, country, strength (how good its players are made), kits,
  a league and a balance. Step 4 adds budgets, reputation and facilities.
- A panel is 26 players. Most are from the club's own country, some are Irish players abroad,
  and a few come from anywhere.
- A player has a nationality, age, five attributes, a hidden **potential**, a weekly wage and
  the last season of their contract. Their value is worked out by `PlayerMarket`.

### Calendar

The season is a calendar year. Matches are on Saturdays from the start of March.

| Weeks | What happens |
|---|---|
| Before week 1, and weeks 1–2 | **Spring transfer window** |
| 1–18 | League rounds |
| 10–12 | **Summer transfer window** |
| 19–21 | World Club Cup quarter-finals, semi-finals, final |
| Season's end | Awards, promotion, ageing, contracts ending, youth intake |

A week can later hold a midweek match as well: give the fixture its own `day`, and keep the
week as the step.

### Value, wages and contracts

- Value = €50,000 × 1.14^(rating − 40), so 60 is about €0.7m, 70 is €2.5m and 80 is €9.4m.
- Young players are valued part of the way to their potential. Value falls from 29 on, and in
  the last two seasons of a contract.
- A weekly wage is about 1/400 of the value a player of that rating has at their peak.
- Contracts last one to five seasons. Until step 4 they renew by themselves.

### Transfers (step 4)

- **Buying.** Bid to the club, then agree wage and length with the player. A club's asking price
  is the value, times more for a key player, times less if they are listed or near the end of
  their contract. Players weigh wage, the club's strength and how much they would play.
- **Selling.** List a player, or answer bids that arrive in the inbox.
- **Free agents** can sign outside the windows. A player in the last six months of a contract can
  agree to join another club for next season for nothing.
- **AI clubs** act once a week in a window. Each looks for its weakest position compared with its
  league, and shortlists players it can afford, so the cost stays low with 70 clubs.
- Loans come after permanent transfers work.

### Money (step 4)

*As built, scouts are free, and more of them and other helpers are paid by the week (`Backroom`). The sack can be turned off on the Club screen.*

Income: gate receipts each home match (grows with strength, league position and the opponent),
sponsorship and prize money at the season's end, cup money and player sales. Costs: wages each
week, fees, staff, academy and scouts. The board sets a transfer budget and a wage budget at the start of
each season, and an aim for the season. Missing it by a lot loses the board's
confidence, and running out of confidence loses the job. A club in debt can't buy.

### Scouting and youth (step 4)

- Attributes of players at other clubs are shown as a range that narrows as a scout watches them.
  Potential is always in words, never a number. *As built:* three scouts, at no cost, who also
  suggest somebody every four weeks when one of them is idle.
- Each club gets a youth intake of three or four 16 to 18 year olds a season, better for clubs with
  better academies. The academy level is something to spend on.

### How results are worked out

`MatchRunner` plays a full match and takes seconds. `MatchSimulator` is instant. In Pro World
only the managed club's own match uses `MatchRunner`, and all 34 others in a week are instant.
The two give similar scores and care about ratings about as much; keep them that way. When there are scorers and player ratings,
both must report them in the same form.

## Build order

Each step should be several small pull requests that leave the game playable.

### 1. Foundations — done

- [x] Design (this file)
- [x] Leagues as data, saves with versions, several save slots, decisions as instructions
- [x] Pro World: clubs, players, contracts, values, a season to play or simulate
- [x] World Club Cup
- [x] Ageing and development towards a player's potential, contracts renewing (a proper youth intake
  comes with step 4; until then a youngster replaces each player who retires)

### 2. Matchday as a manager — done

Watch your match from the sideline with speed controls, or play it. Change tactics and make up to
five substitutions in the match menu. Scorers, ratings and team statistics follow, and count
towards each player's season. The tactics editor sets the formation, roles, instructions and who
runs where at kickouts and frees, and keeps named tactics.

Players can be hurt or sent off during a match, and a straight red card misses the next one.

*Not done:* a manager's instructions for one opponent, and skipping to the end of a watched match. Matches simulated instantly (every one but
the manager's) have no substitutions.

### 3. Squad life — mostly done

Training focus by player and team, form, morale, injuries, suspensions, an inbox that brings
decisions, and a news feed.

Built: energy, injuries, form, morale, training for the whole squad, promises of games, bans for red
cards, an inbox. Still
to do: form from real player ratings (it follows results for now), training for one player,
team talks, a news feed from around the world.

*Needs:* step 2's player ratings (for form), an `InboxMessage` resource whose buttons
are decisions, and a weekly update that runs when a week is completed.

### 4. Transfers and money — done

As described above. Pro World comes alive here.

Built: income, wages, budgets, the board's aim and mood, the academy and youth intake, contracts,
free agents, bids both ways, the other clubs' transfers, scouting, the sack, job offers, loans
(between other clubs too), news of the other leagues, and signing players for next season when
their contracts are ending (`EarlyDeals`, once the last window has closed).

*Needs:* step 1's contracts and values, and step 3's inbox for bids and answers. If transfers
come before squad life, build the inbox first.

### 5. Player Career — done

The same world seen from one player: `Career.controlled_player`. You play one position, the AI
manager picks the team, and training, contract offers and moves come to you. In matches you control
only that player. How it works is in `CLAUDE.md`, "Player Career".

- [x] Create a player, plan each week, win the manager's trust and a place in the team
- [x] Matches as one player: call for the ball, come on, and be taken off
- [x] Growth, contracts, transfers, loans, helpers, sponsors, awards and retiring
- [x] Call-ups: a World Series after the cup, for the four provinces and four other countries, picked
      from every club. In Player Careers only, so managers' seasons are as long as before.
- [x] Something to aim for each match: a target from the manager, counted on screen as they play
- [x] A life outside it: a friend and a rival at the club, reporters, signed messages, and things to buy
- [x] A training session to play each week, on the training ground
- [x] Goalkeepers: kinds of keeper, targets, records and awards of their own, every kickout to take, and play
  hurried on while the ball is far away
- [x] Saves by hand for a goalkeeper: pick the side and dive, with a drill for it
- [x] Something to aim for each season: an ambition of their own, club records to break, milestones, the team
  of the week, and a page of the days worth remembering
- [x] Trademarks: up to three things they are known for, picked as they improve and felt in matches
- [x] Managers with characters of their own who come and go, and being captain, with the half-time talk
- [x] Longer stories whose answers come back weeks later, and being known for the kind of person you are
- [x] Going into management after retiring, in the same world (one person only)
- [x] A few people with a player each in one career, at one computer. They take turns, and play the same
      match together when they meet or are team-mates.
- [x] The same from several computers, by sharing a career as managers do (step 6). A friend joins with a
  player of their own, at the host's club if they like. The last person in a match to finish the week plays
  it, and the others in it are asked to play too. The computer plays for those who don't.

### 6. Multiplayer careers — done

Friends manage different clubs in one world, a host keeps the save.

- [x] Up to eight managers in one career, Pro World or county, each with their own inbox, dealings, job
  and honours (`Managers`). They can bid for each other's players; the answer comes from the inbox.
- [x] Taking turns at one computer. The week is played when everyone has finished it. Two managers who
  meet can play each other, watch or simulate.
- [x] Sharing it between computers: one hosts from the Managers screen, the others use Join a friend with
  the host's address and a code. Everyone does their week at the same time. The host keeps the only save.
  A manager whose computer isn't connected is played at the host's until they join again.
- [x] Head-to-head matches between managers at different computers, played live. The second to finish their week asks,
  and the other plays, manages from the sideline, or would rather have it simulated.
- [x] The same in Player Careers, for up to four people in one match. Nobody has to join in, or be waited for.
- [x] Several people with a player each (Player Career), at one computer or several.

**Playing over the internet.** The game connects straight to an address, over UDP port 24642. On one home
network that is all it takes. From another house, something has to let the connection in:

| Way | Cost | What it takes | Drawbacks |
|---|---|---|---|
| A tunnel such as playit.gg | Free: custom UDP, up to four ports | The host runs its app and makes a UDP tunnel to port 24642; friends type the tunnel's name and port | Everything goes through the service's computers, which adds some delay |
| A private network app such as Tailscale | Free for up to six people | Each friend installs it and signs in; the host's address in it starts with 100 | Nothing to build, but everyone needs the app |
| Port forwarding on the host's router | Free | Send UDP port 24642 to the host's computer, and give friends the public address | Fiddly, and impossible where the broadband provider shares one address between homes |
| The game asks the router itself (UPnP, built in to Godot) | Free | A small addition | Many routers have it off, and the same limit as above |
| Steam | A fee to put the game on Steam | A Steam build and an add-on; friends invite each other | Only worth it if the game is going on Steam |
| A small relay server of our own | Monthly rent | Writing and looking after it | Something to keep running and pay for |

Cathal chose the tunnel on 2026-12-28, as friends have nothing to set up. The host's steps are in
`tools/package/READ-ME.txt`. It has been tested only with a stand-in for the tunnel (`tests/udp_tunnel.gd`).
Steam is still the best if the game is ever released there. The connection is
not encrypted by the game, so anybody carrying it could read it.

**Live matches between computers.** A match on its own is built (Quick Play, *Friend's Computer*), with the delay
hidden, and so are managers' meetings in shared careers. How it works is in CLAUDE.md. It has been tried with two copies of
the game on one computer over a connection made slow, never between two real ones. The plan it was built from:

*How it would work.* The host's computer runs the match as it does now. Guests send what they press, and get
back where everyone is, sixty times a second, which their screen draws. The other way, where every computer
runs the whole match from the same presses, needs less traffic but every computer must get exactly the same
sums. Godot's physics doesn't promise that between different computers, so one small difference would leave two
different matches.

| Part | What it takes | Size |
|---|---|---|
| Presses from another computer | `PlayerInput` is already the only way in, one for each person. A version that is filled from messages. The mouse has to be sent as a spot on the pitch, not on the screen | Small |
| The state of the match | Positions, what each player is doing, the ball, score, clock and rings, packed small: about 400 bytes, so about 25 KB/s for each guest | Medium |
| A match that only draws | `match_scene.gd` and `ai_player.gd` decide and draw in the same scripts. Guests need the drawing without the deciding, so the two have to be told apart in both. The animation, sounds and crowd only watch the match, which helps | Large, and the main risk |
| Hiding the delay | Guests see everything a little late. Their own player's running can be shown at once and corrected after. Tackles and high balls are judged on timing, so the host has to judge a press by what the guest saw when they pressed | Medium, then a lot of trying it out |
| Around the match | Starting together, pausing, half time, somebody dropping out (the computer takes over their player), results filed once | Medium |

*What it wouldn't do.* The guest is always a little behind the host, so a tight match is slightly unfair to
them. On one home network it should hardly show. Between houses it depends on their broadband. It needs no
outside servers, and friends join by the same address as now.

### 7. Club and County — done

- [x] Provincial championships, the All-Ireland series and the Tailteann Cup, as played in 2026 and
  2027 (`ChampionshipRules`). Left out: New York, neutral venues, weekends when only some
  counties play, and the seeding of provincial semi-finals.
- [x] Eight invented clubs in each county a person manages (`CountyClubs`), whose best players are the
  county's. The manager calls players up and lets them go, with a panel of 24 to 32. The other counties
  have no clubs, which keeps saves small.
- [x] A club championship in the autumn (`ClubChampionship`): two groups of four, semi-finals and a final.
- [x] Taking charge of a club for the autumn (`AutumnClub`): three clubs ask, and the manager can say no
  and skip to next year.
- [x] Provincial and All-Ireland club championships (`ProvincialClubs`), played only while the manager's
  club is in them. Four champions in each province, to keep the winter short.
- [x] The pull between club and county during the county season (`ClubTerms`): clubs ask for their players
  back for a match, which tires the player or sours the club.
- [x] Something at stake for a county manager: a county board with a league and a championship target,
  the sack and offers from other counties (`CountyBoard`). The sack can be turned off.

### 8. Depth for managers — done

Found by going through what Football Manager has and this did not, biggest gap first: the dressing room (characters,
captain, leaders, learning from older players), looking back (awards, records, past seasons), building and asking the
board, a talk at half time, and a page on the next team. Then, after going through a season as somebody new would: weekly
jobs an assistant can take over, fewer jobs asked for on the front page, derbies, where a signing would stand in the squad,
and a newspaper's guess at the table.

*Tried and left out:* telling one player to mark an opponent. Over 56 matches it gained nothing that could be measured.
Promises of games were there already (`SquadLife.answer_wants_games()`).
Since then: clubs run by the computer that build (`ClubBuilders`), and players who fall out with the manager or each other (`FallingOut`).

## Open questions for Cathal

Work goes ahead on the assumption in brackets.

1. Should you be able to be sacked, and move to another club's job? (Yes, in step 4, with a
   setting to turn it off.)
2. Is a season of 18 league matches and up to three cup matches the right length? (Yes. It is
   about 21 matches, and any of them can be simulated.)
3. Can you see the potential of your own young players? (Only as stars.)
4. After the foundations, is it matchday as a manager next, or transfers? (Matchday, because
   form, injuries and player ratings all depend on it.)
5. In a Player Career, is 18 years old and rated 55 the right start? (Yes. Only the smaller clubs
   would play you.)
6. Should your player keep their place by themselves when you let go of the controls? (Yes, so that
   there is less running back.)
7. Is money in euro everywhere? (Yes, to keep it simple.)
