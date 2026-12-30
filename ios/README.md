# Family apps for iOS

The family apps, native. One app per job, the way the website installs as
separate home-screen apps: **Practice** now, Calendar and others later. They
all come from one XcodeGen project (`project.yml`) and share
`Packages/MasonKit`:

- `Config`: the family Supabase, the website, and each app's sign-in redirect
  (`<bundle id>://auth-callback`).
- `Session`: one Google sign-in, the same account as family.mason.io. It's kept
  in the keychain group every app shares (`io.mason.shared`), so signing in to
  one app signs in to all of them.
- `Theme` and `SignInView`: the house look and the first screen.

Plan: `docs/plans/2026-10-15-001-feat-ios-practice-app-plan.md`.

## Practice

Andrew's alone, as on the website (`family_members.role = 'owner'`). It opens
straight into the website's quick log (`src/lib/practice/quick-log.ts`): a card
per active piece, tap to start timing it, tap again to stop, tap another piece
to switch. The rules are ported in `Practice/App/QuickLog.swift`; keep the two
in step. Everything else about practice is set up on the website.

- Technique and Sight Reading share the first row at half width. Long-press a
  card for its note and duration. For an active piece they're a standing plan:
  the entry holding them is left repeating every day (`repeat_interval_days`,
  the website's repeat), so the nightly rollover brings both back tomorrow. A
  rotation piece's are the day's (`QuickLog.cadence`). The sheet's first
  section sets today's time by hand, in five-minute steps: a tile is all one
  tap, the one that starts and stops its timer. "Practice progress" opens the
  website's chart of the same name (`Practice/App/PracticeProgress.swift`): the
  piece's total, week by week, and for a movement its whole work's too.
- The timer runs on the phone and writes what the website writes to
  `practice_tasks` (`started_at` on start, `timer_remaining_seconds` and
  `ended_at` on stop). The website doesn't see a timer running on the phone
  until it stops.
- Writes queue on disk and go when there's signal, oldest first.
- A Live Activity shows the run and today's total on the Lock Screen and in the
  Dynamic Island, with a Stop button (`StopPracticeIntent`, run in the app's
  process).
- A timer stops itself an hour after the last interaction (a tap, or opening
  the app), logged as stopping at that hour. The Live Activity's clocks stop
  there too; the stop is written then if the app is recording, else the next
  time it runs.
- Every run is recorded (`AudioCapture.swift`, `PracticeRecorder.swift`): mono
  AAC, 128 kbps, about 58 MB an hour, always from the iPhone's own microphone
  whatever headphones are connected, with the screen locked too. For analysis
  to come; nothing plays them yet. There's no switch and nothing on screen,
  except one line when recording or uploading is broken. A phone call, or the
  app being killed, ends the file; the run carries on in another.
- Recordings upload in the background (`RecordingUploads.swift`) to the private
  `practice-recordings` bucket, then get a row in `practice_recordings`
  (migration 00248), readable only by whoever recorded them. The phone's copy is
  deleted once both are in.
- Tapped the next piece late? "Started earlier?" sits above the running bar for
  as long as that run lasts, if the timer was switched straight from another
  piece. It takes a rough number of minutes from the last piece
  (`PracticeTimer.backdate`), and its recording from then on. The audio isn't
  cut: the file gets two rows, each with its `offset_seconds`, both marked
  `edited` (migration 00249), because where they meet is only a guess. So a
  recording's row is written once the run after it ends, or at once if none
  follows. Setting a piece's time by hand moves no audio.
- A home screen widget shows today's total, climbing by the minute while a timer
  runs. The app hands it what the phone knows through the app group; every 30
  minutes or so (iOS decides) it also reads the log itself with the shared
  sign-in, to pick up practice on the website. The larger of the two wins, so
  time removed on the website shows once the app has next opened.
- The look is Liquid Glass on a warm mesh backdrop (`PracticeStyle.swift`):
  glass tiles that fill with colour toward each piece's goal, a ring for the
  day, and a floating bar with Stop while a timer runs.
- `--demo` runs on a made-up day with no sign-in or recording, for the simulator;
  `--demo-running` also starts a timer.

## Music Minus One

Andrew's play-along app: a song's instruments are separate, time-aligned audio
tracks (the clarinet, cello and piano of a trio); mute your part and play along.
Installed straight to his phone (`scripts/install-on-phone.sh MusicMinusOne`),
no TestFlight. Bundle id and URL scheme `io.mason.music-minus-one`.

- The phone is the source of truth and works offline: the library is a JSON
  file with the audio beside it. Changes go to `music_songs` (one row per song,
  tracks and markers as JSON, last write wins) and the audio to the private
  `music-minus-one` bucket whenever there's signal; another phone pulls both.
- Playback is one player per track into a submix (track volume and pan), then a
  time-pitch unit (speed in 5% steps, pitch kept), all started at one shared
  instant so the parts stay locked together.
- Songs can be grouped into an album or work (a trio's movements), listed
  together in movement order; previous/next on a song moves within it.
- Slowing down has a test switch (the label between the times above the
  waveform) cycling three engines: Apple's time-pitch on the mix, Apple's on
  each part at its finest setting, and Signalsmith Stretch (vendored, MIT) fed
  by a background thread into a short buffer. One will win and the switch go.
- Markers carry a measure number, entered as they're dropped. Tapping one plays
  from there (auto-play), optionally after a count-in: the recording starts that
  many beats early (at the song's one tempo) under a big countdown.

## Todos (Mac)

A native to-do app for the Mac, in `Todos/` (scheme `TodosMac`). The to-do list
lives on the Mac in a file, so opening it and every action are instant; the
website stays as it is for the rest of the family. `TodosMac` isn't in the CI
matrix, which builds for the iPhone simulator.

Focus mode (⇧⌘F, or the one toolbar button on Today) is the website's: one Today
to-do at a time, no skip. E completes, S snoozes until tomorrow, the ⌘ When keys
move it, Esc leaves. New to-dos are ⌘N or C; there's no add button.

## Todos (iPhone)

The same list and sync (`Todos/Shared`, `Todos/Sync`) with its own screens in
`Todos/iPhone`, scheme `Todos`. Installed with `scripts/install-on-phone.sh Todos`.
It isn't in the CI matrix yet, which runs each scheme's tests; the shared rules
are tested under `TodosMac`.

No app can take over Siri's "Remind me", so both apps collect from Reminders
instead (`Todos/Sync/RemindersImport.swift`): plain reminders in the default list
move to the Inbox. Anything with a date, a place or a repeat stays, since Todos
doesn't send alerts.

`--feel-test <rows> <results file> [mode]` drives the app with real key and mouse
events (`Mac/FeelTest.swift`), never touching the saved list.

Notes are the website's HTML (`Shared/NotesHTML.swift`), edited natively on both
apps with the rules in `Shared/NoteEditing.swift`. A note outside the tags the
website's editor writes is shown read-only rather than rewritten. Attachments
share the website's table and bucket: files queue on the device and upload once
their to-do has reached the database (`Shared/TodoAttachments.swift`).

## Tuttles

The kids' homework tutor, in `Tuttles/`: an iPhone app (`Tuttles/iPhone`, scheme
`Tuttles`) and a Mac app (`Tuttles/Mac`, scheme `TuttlesMac`, below) on the
same code (`Tuttles/Shared`). Bundle id and URL scheme `io.mason.tuttles` for
both. For a kid it opens on Today (below); chats are in the menu. The tutor's rules
are in `src/lib/tuttles/prompt.ts`.

- `Shared/` is everything that isn't the shape of the device: the store, the
  rules of a chat (`ChatSession`: sending, quizzes, a test run's clock), how a
  reply is drawn, and the study, class and parent screens. `Platform.swift`
  names what differs (images, colours, a card, a page of sections) so the rest
  reads the same on both. A change there is a change to both apps; CI builds
  both.

- Sebastian is under 13, so no TestFlight. `scripts/release.sh Tuttles` also
  publishes an ad hoc build to family.mason.io/install/tuttles (installs only
  on iPhones registered on the developer account; plugging one into Xcode
  registers it). Copies installed from there show a banner when a newer build
  is published (`MasonKit/AppUpdate.swift`); tapping it updates in place.
  `--adhoc-only` skips TestFlight.

- A turn goes to the website (`/tuttles/api/chat`) with the phone's access
  token; the website holds the model key, streams the reply back as plain text,
  and saves the turn once it's finished. A failed turn saves nothing and comes
  back to the message box to send again. The phone reads its threads and
  messages straight from Supabase (`tutor_threads`, `tutor_messages`).
- Photos go to the private `tuttles` bucket (`{student}/{thread}/{photo}.jpg`)
  before the message that carries them. The camera stays open for as many
  pictures as it takes and closes on Done.
- Replies are Markdown with LaTeX and ```visual blocks of JSON (mapping
  diagrams, graphs, number lines, SVG). `MessageBlocks` splits them, SwiftMath
  typesets the math, and `VisualView` draws the pictures; the website's parent
  view draws the same format, so keep the two in step.
- Archiving tidies a chat out of the list; parents still read every chat at
  family.mason.io/tuttles.
- **Vocab** (in the menu beside Classes and Study) is the website's ISEE
  Verbal Reasoning practice (`src/lib/words`, /words), native: a day is
  fifty questions or more (a ring on the home card), over as many 12-question
  sessions as that takes, each with reviews and new words mixed. A miss in
  under three seconds doesn't count toward them (`answerCounts`).
  The words, the schedule and the grading stay on the website; the phone goes
  through `/tuttles/api/vocab` (`src/lib/tuttles/vocab.ts`) and never holds a
  question's answer before it's given. It follows the account picker: a kid,
  or a parent's phone used as one, plays that kid's own session at their
  level (unlike /words, where a parent's answers are saved as the parent's);
  the parent view shows both kids and each one's words, read-only.
  `Shared/Vocab.swift` has the shapes and a session's rules,
  `VocabViews.swift` and `VocabSessionView.swift` the screens. `--demo --vocab`
  opens on it (the demo's sessions are 8 questions, to play through quickly),
  `--vocab-late` starts a session two questions from its end,
  `--vocab-slow` makes every answer take two seconds to save,
  `--vocab-second` has one session done and a second under way (with
  `--vocab-late`, finishing it fills the day's questions), and
  `--vocab-sort` opens on sorting out the words known already
  (`VocabSortView.swift`).
  The kids have 200 words each to master by the day before the test, and no
  stages (`Shared/VocabGoal.swift`, `src/lib/words/goal.ts`, the lists in
  `src/lib/words/goal/`). Mastered is right on three different days since the
  last miss, a week or more from the first to the last, one of them a synonym
  question; a miss after that takes it back off (`MASTERY` in
  `src/lib/words/schedule.ts`). A day asks for 50 to 100 questions by how far
  along they are, settled when the day begins (`words_goal_days`). A refresher,
  ten mastered words on top of the day's questions, comes every third day.
  On a day begun and not finished Sebastian's own iPhone reminds them an hour
  after they stop and hourly until it's done or 9 PM (`VOCAB_NUDGES` in
  `src/lib/tuttles/study-plan.ts`; the phone sends them itself,
  `Shared/VocabNudges.swift`). One tapped opens two minutes of questions, which
  pays 10 coins at once; `--vocab-goal --vocab-stretch` opens the demo on it.
  Every ten more words mastered pays a gem and 50 coins. `npm run
  verify:words-goal` checks it, and `npm run words:parity` writes what the
  app's tests hold the Swift to. `--vocab-goal` opens the demo part way there.
  The stages and bosses below are only in the parents' own Vocab.
  An ordinary session of theirs opens on the stage's boss with
  something to say (`VocabBosses.swift` has each boss's lines, in order) and
  ends on its chest, full screen (`VocabChest.swift`: wood, silver or gold by
  how the session went): tapped, it bursts open and its coins pour out and are
  counted, and then the session's numbers follow. Its sounds are made in code
  (`VocabChestSound.swift`), ambient like Math's: quiet when the phone is on silent.
  Chests and which line comes next are kept only on the phone, with the rest
  of what it keeps for Vocab. `--vocab-offline` is the way to see both
  (with `--vocab-late`, one question from the chest).
  The map of stages is drawn on a landscape (`VocabLandscape.swift`): each
  stage's ground and scenery in code, moving a little, with the stages still
  ahead under a haze. `--vocab-path --vocab-climb` shows all twenty.
  For a kid with no goal from the website, the Progress screen says how far along they are (`VocabKnownMeter`): about how
  many of the 200 most important words they know, where they began, and the 160
  that would be ready. It's the website's estimate from every answer they've
  given (`src/lib/words/known.ts`, `/tuttles/api/vocab/known`), kept on the
  device for when there's no connection. On the Mac,
  `--demo --render-known=<file.png>` draws it with no window.
- After a miss, a word with a picture shows that and a short sentence in place
  of the written lesson (`Shared/VocabPictures.swift`). Both ship in the app, in
  `Shared/WordPictures`: `<word>.heic`, and the sentence in `sentences.json`.
  `--demo --vocab --vocab-pictures` asks words that have one.
  They cover the words on each kid's list not mastered by December 29, 2026; the
  pictures come from ChatGPT, 900 pixels square, with no lettering in them.
- A parent's account menu picks who the phone is being used as: one of the
  kids, or the parent themselves ("Andrew", `ChatStore.Viewer.parent`). As
  themselves a parent has one menu with two groups. The first is about the
  kids: the **Parent Dashboard** and This week. The dashboard
  (`Shared/ParentDashboard.swift`, `/tuttles/api/parent/dashboard`) is the
  parents' one look at how the kids are doing, with no pages of Vocab's,
  Reading's or Math's own beside it. Both kids at once, no picking between
  them: today's Vocab minutes, Reading passages and Math questions in one
  table, with how many of each were right; the last four weeks of each as
  charts (how much a day, and % right over a trailing seven days); and the
  words each kid needs to work on, a line a word with how often it was missed
  (and the way to all their words).
  The second,
  "Yours", is the parent's own Vocab, Math and house (`Route.myVocab`,
  `.myMath`, `.myHouse`), kept apart from the kids' and played at Sebastian's
  level (Middle). The shell tells the store which group the open place is in
  (`ChatStore.play(own:)`), and Vocab's, Math's and the house's requests
  then name the parent's own id in `X-Tuttles-Kid` (`authorize(mine:)`);
  the website sets them up the first time (`parentSelf` in
  `src/lib/tuttles/tutoring-as.ts`, `PARENT_LEVEL` in `src/lib/tuttles/vocab.ts`).
  A parent's chat list is their own: their briefings and the chats they've
  started (`ChatStore.parentChats`; the plain ones from before 26 November
  2026 were made for the kids and stay out). A chat they start is theirs,
  typed or spoken: it names the parent's own id too, and the tutor talks to
  them as an adult (`parentInstructions` in `src/lib/tuttles/prompt.ts`); a
  briefing stays about the kid. Parents never appear on the street,
  the Math board or the summaries, which list only the kids.
  `--demo --dashboard -tuttles.viewer.demo parent` opens on the dashboard;
  `--vocab --mine` (or `--math`, `--house`) on the parent's own.
- `--demo` runs on canned chats with no sign-in (`--open <n>` opens one). The
  simulator is the demo without the flag, so tapping its icon there opens
  straight in; `--live` is the real app there, sign-in and all, and so is
  `--website <url>`, which points the chat at another server.

- `scripts/preview-on-phone.sh <udid>` puts the code as it is on a phone as
  "Tuttles Preview", beside the real app: the demo's sample data, no sign-in
  and no way to the family's records.

### Today

`Shared/TodayView.swift` and `StudyPlan.swift`: what a kid opens Tuttles to,
on the iPhone and the Mac. What they have to do today for the ISEE, how far
they've got with each, and the way into it. The first opening of a new day
starts there too.

- What's asked is on the website, in `src/lib/tuttles/study-plan.ts`: the
  minutes of Vocab and Formulas for each level, and days off. The app draws what `/tuttles/api/today` sends, so
  changing any of it is a deploy, not a new app. `npm run
  verify:tuttles-study-plan` checks it.
- One practice section a day until the day before the test: the one
  Practice Tests has next (`src/lib/tuttles/sections.ts`), done when one is
  finished that day. If the app has none to give, the day's is on Test
  Innovators and checked off by the kid (`tuttles_study_checks`).
- The last week and the next are kept on the device, so it opens with no
  connection, and Vocab, Formulas and Reading count from the device's own
  numbers where those are ahead of the website's.
- The Parent Dashboard opens with each kid's tasks for the day, done or not
  (`DashboardStudy`). No more than that: Andrew asked for it plain.
- The demo is one app (`DemoFamily.swift`): what's done as Oscar or Sebastian
  shows on their Today and the Parent Dashboard until it's closed. Its Vocab
  session is a short one that counts as the whole day.
- `--demo` opens on it: `--today-done` and `--today-off` are its other days, and `--chat` opens on a new chat instead. On the Mac,
  `--demo --render-study=<file.png>` draws it with no window.

### Reading

`Tuttles/Shared/Reading`: ISEE Reading Comprehension practice, one passage at a
time. On the Mac a passage has the window to itself (the sidebar goes, as for a
Math run): the passage down the left, its questions down the right, and a clock
at the top counting up from nothing.

- On the iPhone the passage has the whole screen, with the questions in a panel
  over the bottom of it (`ReadingPanel`): down to read, pulled up to answer
  with some of the passage still showing, or up nearly all the way. The big
  button goes to the next question not answered. Going over it, the pick and
  the answer come first with the lesson under them. The clock leaves out time
  away from the app, and the screen stays on.

- The two levels follow the real section (`ReadingRules`): Lower Level asks 5
  questions of a shorter passage and has about 5:00 for each, Middle Level 6
  questions of a longer one and about 5:50. Both ask four-choice questions of
  the test's six kinds (`ReadingKind`). The level is the kid's Vocab level.
- The highlighter is on from the start: dragging across the passage marks
  whole words, clicking a mark takes it off (`ReadingPassageText.swift`, a text
  view on each). On the iPhone a finger moving across the words marks them, up
  or down scrolls, and held still a moment it marks whichever way it goes; a
  tap on a mark takes it off. Choices are crossed off as in Vocab. Any question can be
  opened at any time from the numbers above it, or with the arrow keys; 1 to 4
  pick a choice, and a pick can be changed or put down again.
- Nothing is marked until every question is answered ("Finish and mark it").
  Then the same screen goes over it: each miss says what kind of wrong the
  pick was (`ReadingTrap`) and why, why the answer is right, and one thing to
  keep for that kind of question, typed out the first time as Vocab's and
  Math's misses are, with the words that settle it shown in green in the
  passage and scrolled into view.
- The passages ship in the app (`Reading/Bank/reading-<level>.json`), three to
  a level, all placeholders written for it (`"source": "placeholder"`). Every
  question quotes the words that settle it (`evidence`), which is how the
  passage finds them; `ReadingTests` checks each quote is there. Published
  passages can't be added to these files: this repository is public.
- What's done is kept on the device, a file per kid (`ReadingStore`), and each
  passage's score is sent to `/tuttles/api/reading/results`
  (`tuttles_reading_results`) so the Parent Dashboard can count it. The
  scores come back down to the kid's other devices, so a passage done on the
  Mac isn't given out again on the phone; the picks don't, so it can only be
  looked over where it was done. Its chest pays into the house's purse.
- `--demo --reading` opens on it (`--reading-lower` for the Lower Level's),
  `--reading-start` straight into the next passage, and `--reading-review` on
  one already marked, with two misses (`--reading-questions` has the iPhone's
  questions already up). In a debug build
  `--render-reading=<file.png>` draws a passage to a picture without opening a
  window (`Mac/DebugRender.swift`).

### Practice Tests

`Tuttles/Shared/Sections`: one ISEE section a day for each kid up to the test
(2027-01-11), taken against its real clock and then gone over.

- The website keeps the questions and the results, and chooses what's next
  (`/tuttles/api/sections`, `sectionPlan` in `src/lib/tuttles/sections.ts`):
  the kind each kid needs the most help with, by the real estimate of their
  stanine (not the one shown, which only goes up), leaving out questions raced
  through. At most two days running and three in a week of one kind, and none
  goes a week without. Today's is settled by how things stood when the day
  began. `ASKED_FOR` there sets a day's by hand.
- Reading sections are whole tests of the passages already loaded for Reading,
  the last ones first; Reading's own practice leaves those alone
  (`SectionStore.passages`). The other three come from `tuttles_sections`
  (`scripts/sections/upload-sections.mts`), then from sections written for
  Tuttles (`src/lib/tuttles/sections-content`, made by
  `scripts/sections/build-original.mts`), which the parents' side says aren't a
  published test. Nothing from a published book is ever committed.
- The clock stops when the app's left, and a section can be picked up where it
  was (`SectionAttempt.Saved`). When time's up it can be marked, or finished
  for practice: the score then says how many were right in the time.
- Racing through doesn't finish it (`SectionRush`): with time left, three or
  more questions too quick to have been worked out, and mostly wrong, have to be
  gone back to first. Whatever's still rushed at the end is on the parents'
  score line (`rushed` in `src/lib/tuttles/sections.ts`, the same rule).
- Afterwards each miss is tried again with no clock before it's explained. A
  pick too quick to have been read isn't taken, and after a second miss Next
  waits about as long as the explanation takes to read.
- A parent's Practice Tests (`SectionParentViews.swift`) goes through the same
  misses with the kid: how each was missed, something to ask, the answer only
  when it's asked for, and a tick once they've gone over it.
- `--demo --sections` opens it (`--sections-start [math|reading|…]`,
  `--sections-review`), and `--demo --section-review` the parents'. On the Mac
  `--render-sections=<folder>` draws every screen with no window opening.
- A question's picture (`SectionPicture.swift`) fills the page when it's
  tapped; on the iPhone it can be pinched, dragged and double-tapped. The clock
  keeps going. `--sections-picture=<file.png>` puts any picture on the first
  maths question, to see how it reads.
- A section of 20 questions or more gets an estimated stanine, or two when it
  falls between (`Stanine.swift`), for the kid and the parents. It's from ERB's
  2021 "What to Expect on the ISEE": raw to scaled scores, and the quartiles of
  applicants to 6th grade (Lower) and 8th (Middle), 2018–2019. ERB doesn't
  publish where each stanine starts, so that's read off a normal curve through
  the quartiles. Only what was right in the time counts.
- `npm run verify:tuttles-sections` checks how they're chosen and every question.

### Likely stanines

How ready each kid is for the four sections, as a range of stanines: on their
Today, and for both of them on the Parent Dashboard. A tap shows how each has
moved, day by day (`Sections/Readiness.swift`).

- The website works out the share of a real section they'd likely get right,
  low end and high end (`src/lib/tuttles/readiness.ts`, sent by
  `/tuttles/api/readiness`), and the app makes stanines of it with
  `Stanine.swift`, as for a section taken.
- Practice sections count most. Before there are any, Verbal goes by Vocab,
  Reading by its passages, and the two math sections by the Math game's
  questions, each the first time it's met. Formulas and Times Tables don't
  count: they aren't like anything on the test.
- "Not yet" means there's too little to say: less than about one whole section.
- The range is where two scores in three should land. How far each kind of
  practice could be from the real test (`OFF`) is judgment, not measured.
- Nothing about it is red or green, a low one least of all.
- `npm run verify:tuttles-readiness` checks the rules. `--demo`'s ranges are
  made up and don't follow what's done in it.
- What's shown only goes up, and by one stanine at a time at either end
  (`src/lib/tuttles/stanine-steps.ts`). When the real estimate is further
  ahead, it catches up a step at a time, each after more work in that section.
  Each step is kept in `tuttles_stanine_steps` with the real estimate beside
  it, and the real one now is `real` in what's sent.
  `npm run verify:tuttles-stanine-steps` checks it, and that its norms are
  `Stanine.swift`'s.
- When one goes up, a celebration takes over the app and pays 250 coins and a
  gem (`Sections/Raise.swift`, `RaiseCelebration.swift`). The best celebrated
  is kept with the house, so it's once for all their devices. The first
  estimate is only where it starts. It waits for any game or section to be
  over, and on a parent's device used as a kid it shows only what went up
  during that use.
  `--demo --raise` shows it.

### Formulas

`Tuttles/Shared/Formulas`: the math formulas the ISEE expects them to know by
heart, a few minutes a day until they do. On the iPhone and the Mac.

- The test gives out no formula sheet, and ERB, which makes it, publishes no
  list of what to memorize. `FormulaSheet` is put together from the standards
  and samples in ERB's "What to Expect on the ISEE" for each level, the kinds
  of question in Math's bank, and the published prep lists. Each formula says
  which levels it's for. Cones, spheres, the distance and midpoint formulas
  and the quadratic formula are left out: the bank never uses them, and the
  prep lists disagree about them.
- A formula is mastered once it's right on the first try on three different
  days, with longer between them each time; a miss starts the count over
  (`FormulaMastery.swift`) and is asked again that day, until it's been given a
  real try rather than tapped through. Each day asks for the ones that are up again and
  some not met yet, 15 at most. A mastered one is never asked for again, so
  the days get shorter and once they're all mastered Formulas isn't on Today
  at all; practice is still there for whoever wants it, and a miss there puts
  that formula back in the count. The website works out the day's amount by
  the same rules (`formulaToday` in `src/lib/tuttles/formulas.ts`) for Today
  and the Parent Dashboard, which shows how many each kid has mastered and,
  behind that, every formula.
- The quiz is the day's formulas. The first time, it asks
  which formula is right; after that, mostly to use it, with new numbers every
  time (`FormulaMaker`). Every wrong choice is a mistake somebody makes and
  says what the mistake was. A miss stays on the question, with why, until
  they get it right, and it's asked again at the end. "Practice more" is ten
  extra: getting one right before it's due doesn't count, but a miss does.
- The sheet has every formula for their level, with a picture, an example and
  what to look out for.
- The time is counted while the quiz or the sheet is open (`FormulasStore`),
  90 seconds at most between touches. It's kept on the device, a file for each
  person, and each day's total goes to `/tuttles/api/formulas/days`
  (`tuttles_formula_days`), a row for each device, which the Parent Dashboard
  adds up. How well each formula is known goes along with it
  (`tuttles_formula_known`), so their phone and the Mac agree. No coins.
- `--demo --formulas` opens on it (`--formulas-lower` for the Lower Level's),
  `--formulas-start` straight into a quiz (with `--formulas-new`, before
  any have been met, or `--formulas-mastered`, once they all are), and `--formulas-sheet` on the sheet.

### Times Tables

`Tuttles/Shared/Times`: teaches the times tables, 2 to 12, a few facts at a
time (made for Oscar, 2026-12-23). 7 × 8 and 8 × 7 are one fact: 66 in all.

- **The game** (`TimesFall`, drawn by `TimesFallView`) is the main thing (Andrew,
  2026-12-23): facts fall and the answer has to be typed before one lands on
  Tuttles. Ten right is a level: faster, more at once, harder tables. Like
  Tetris it can start at any of levels 1 to 10, where an answer is worth that
  many times as much, and twice as much again caught at the top. It goes on
  until one lands. The facts they're worst at come up more
  (`TimesRules.weakness`: how long each takes and how often it's missed,
  against the rest of theirs), and one in five is one of their worst from a
  table the level doesn't have. One still being learned
  falls slower, up to level 3; there are no hints. A wrong answer
  drops everything a little, and that fact is worth half. Pay is `TimesPay` (`HousePay.swift`).
- **The top 10s** on the end screen are games, today's and of all time, as
  Math's are (`TopTen.swift` draws both): `board` from `/tuttles/api/times`,
  `topGames` in `src/lib/tuttles/times.ts`. They start with the first games
  played once they were there (`tuttles_times_games`); games from before the
  speed went up were easier, and only each kid's best was kept.
- **Practice** (`TimesRound`) is 20 typed answers. A new fact is tried cold, so
  the ones he has go by quickly; one he doesn't is taught, with a way to work
  it out (`TimesFact.trick`) and dots, and he types the answer himself. It
  comes back two questions on and again later. After three taught, no more
  new ones that round.
- **Known** (`TimesKnown`) is right and under three seconds on different days,
  going up once a day at most. A miss starts it over. Known facts come back
  after 3, 6 and 12 days, sometimes as 7 × ? = 56.
- A fact they know that lands with less than three seconds to answer isn't
  counted as a miss: every game ends with one landing.
- **Speed**: each fact keeps how long a right answer takes lately (each new one
  is a third of it). "Average times" lists them, the slowest first, on Times
  Tables and on the Parent Dashboard (`TimesSpeeds.swift`).
- **The day's amount** is right answers, not minutes (`timesGoal` in
  `src/lib/tuttles/times.ts`): with nothing known, 40 for Oscar, two or
  three minutes at most; fewer as facts are known, 10 at least, and none once
  all but three are. Sebastian isn't asked for any (Andrew, 2026-12-26). It's settled the first time the
  website hears of a day (`tuttles_times_days.goal`), so a day that's done stays
  done. It's on Today from 2026-12-23.
- `/tuttles/api/times` keeps the days and the facts, merging a
  kid's devices by which answered a fact last. It all works offline.
- It's for both kids, on the Parent Dashboard too.
- `--demo --times` opens on it (`--times-new` with nothing learned),
  `--times-start` straight into practice, `--times-play 4` into a game at level 4
  (`--times-auto` plays it by itself).

### Math (iPhone only)

`Tuttles/Shared/Math`: ISEE math practice as an endless runner in the manner of
Subway Surfers. The kid runs through the school, a teacher behind throwing math
problems into the way; anything hit means a question against the clock, right
to break free, wrong and the run is over. A miss is taught on a screen of
its own before the stars (`MathLessonView.swift`): why their choice was wrong,
how to think it through, and one idea to keep, typed out to read along with
(`Shared/Typewriter.swift`, as Vocab's miss card is) and not passable until
it's all there. The lessons are `Math/MathAssets/bank/teach-<level>.json`,
written by `scripts/math/teach.mts`; without one, the bank's explanation.

- Dodging gets harder over each wave's thirty seconds or so and resets on a
  right answer (`MathGame.swift`, top comment); the pace it resets to and the
  questions' difficulty step up each time. Each right answer moves the run on
  to the next of eleven zones (`MathZones.swift`), five ordinary and six wrong.
- It's SceneKit. Characters and a few props are Kenney's public-domain kits in
  `.glb` (`Math/MathAssets/models`, read by `MathGLB.swift`); the school itself
  is built in code. Sounds are in `Math/MathAssets/audio`, rebuilt by
  `scripts/math-audio`. Both folders have a `CREDITS.txt`.
- Questions ship in the app (`Math/MathAssets/bank`), written by
  `scripts/math/import.mts` from Andrew's sheet of questions (a copy, the
  fixes found by checking every answer, and the figures are in
  `scripts/math/source`), so it plays
  with no connection. Runs, answers and how the kid looks are kept on the phone
  (`MathStore.swift`) and go to `/tuttles/api/math/sync` when there's signal;
  what the parents see of it is on the Parent Dashboard (the day's questions
  and % right, `/tuttles/api/parent/dashboard`; `/tuttles/api/math/summary`
  is kept for apps from before that).
- What it pays goes into the house's purse as coins (below). Everyone runs as
  themselves; their look is free to change ("Look" on Math's first screen).
- For the simulator, with `--demo --math`: `--math-open` opens it without
  today's Vocab, `--math-run` starts running,
  `--math-auto` plays by itself, `--math-god` can't be caught, `--math-level 6`
  starts in the sixth zone, `--math-shop` opens the look editor,
  `--math-lower` uses the Lower Level bank, and
  `--math-figures middle 12` shows six of that level's figures from the 13th.

`Tuttles/Shared/House`: what Vocab and Math are played for. Each kid has a
house on a street the two share: rooms bought with coins (two with gems), and
in each room fixed spots, each with its own things to choose between.

- One purse for both games (`HouseStore.swift`). What each game pays, and why
  those amounts, is `Shared/HousePay.swift` (the economy of 2026-11-26, about
  300 coins for a good day of both): Vocab pays by the chest at the end of a
  session and for bosses (for the kids, every ten words mastered), and Math by a run's stars, its only score, 10 to a
  coin; a gem for a boss beaten, and for a day's 20 Math questions with 15
  right. Vocab's winnings wait in its own store until the day's
  questions are done (a chest not banked by midnight is lost, a boss waits), each under
  a key so nothing is paid twice. A house kept under the first economy
  (`HouseState.economy` 1, with back pay) starts again empty.
  The best of it pays the most: a Vocab session with every answer right is a
  perfect chest (60, not gold's 40); the day's questions done with every chest of
  the day gold (at least three) is a golden day, a gem and 100 coins; in Math
  right answers in a row multiply up to ×3 (the ninth), the day's first 20 all
  right is a perfect day (a second gem and 100 coins), and a run with the most
  stars yet pays its coins twice (up to 300 more), once a day. All of it is in
  `HousePay.swift`, checked in `testTheBestPaysTheMost`.
- Every house is given 1,500 coins to start with (`HouseState.startingCoins`,
  kept in `gifts` so it's never given twice), shown to the parents as "To start".
- Vocab and Math have the same button at the top right (`HouseStatusButton`
  in `HouseViews.swift`): today's Vocab questions against the day's goal (a ring,
  then a tick), the coins and the gems. Tapping it slides the house up over
  the game, with an X at the top left to put it away. Vocab's
  first screen opens the purse too, so its winnings are in as soon as the
  day's questions are done. (The Mac, with no house, keeps the streak there.)
- Math's end screen has a stars top 10 of runs, today's and of all time
  (`top` from `/tuttles/api/math/sync`, `topRuns` in `src/lib/tuttles/math.ts`):
  the kids' runs since stars were the score, and a parent's own when they play.
- Rooms, spots, things and prices are all in `HouseCatalog.swift`; the prices
  are checked against a day's pay in `Tests/HouseTests.swift`.
- Each kid puts each room where they like and can move it later, free
  (`HouseLayout.swift`). Every kind of room is its own size, a rectangle of
  square metres on a 20 metre lot; it goes anywhere, turned any of four ways,
  upstairs or down, so long as the house holds together (`HouseLayout.problem`):
  upstairs a room under all of it (not the garden or the observatory, which
  have no roof), the basement under the hall, the front door opening outdoors,
  and a door into every room. Doors aren't placed: any two rooms that share
  a metre of wall have one (`HouseLayout.doorways`), where both keep the
  wall clear if there's such a metre (a room's things are against its north
  and west walls as it's drawn, so its east and south sides are clear; of
  the other two, whatever metres nothing in the catalogue stands at,
  `HouseLayout.doors(of:)`), and otherwise behind whatever's there, with a
  word while the room's in hand that it would be better turned. Between two
  open rooms it's an arch. Only the hall and the landing don't give way,
  where the stairs are. A room put where it can't have a door is told why:
  it touches no other room, or the stairs are in the way.
  The first room upstairs has to touch the landing, which isn't there yet:
  so with a room in hand upstairs and nothing up there, where the stairs
  come up is marked over the hall, and picking a floor with a room in hand
  takes it to the nearest place on that floor it can stand
  (`HouseState.place(for:on:near:)`). Every house has a hall
  with the front door and the stairs in it, and a landing over it once
  there's a room upstairs; neither is bought (`HouseCatalog.fixtures`).
  Where rooms stand is kept as `HouseState.plots` ([x, z, floor, turn]); a
  house from before rooms had sizes (kept as `cells`, still written for older
  builds to read) is laid out again so it holds together
  (`HouseLayout.settle`).
- The house is drawn from a plan worked out from where its rooms are
  (`HousePlan.swift`): a map a floor, a letter a square metre, with a wall
  wherever two rooms meet or a room meets the open, and doors, arches and
  windows in them. `HouseBuilt.swift` builds one house on its lot from that:
  floors, rooms and what's in their spots (the catalogue's places, written
  for a room four metres square, are spread to fill each room's own size),
  stairs up in the hall and down under them to a basement, walls, and for
  when it's shut a roof over each part of it in the shape and colour chosen.
- It's SceneKit in perspective, from a camera that goes round
  (`HouseScene.swift`), lit the physical way (`HouseLook.swift`):
  photographed floors, wood and plaster (Poly Haven's) in the catalogue's
  colours, soft shadows, and the sun going round with the camera so the
  walls at the back are the lit ones. Furniture is Kenney's kit with
  Quaternius's house pack standing in for the pieces it has a better one of
  (`HouseKit.better` in `HouseThings.swift`); either way a room's wood and
  cloth are its own colours. Nothing's a screen to go into and back out of:
  the town is dragged about, pinched closer and turned with two fingers from
  anywhere (a button at the top goes round to the next corner), and how
  close the camera is says what's shown (`HouseStage.settle`). From far off
  each house is shut, with its roof on. Close to one it opens on a floor:
  the walls that would be in the way come down to a stub (the outside ones
  on the camera's side, and those between rooms), with the doors left
  standing. Closer still the room in the middle of the screen is the one
  you're in, and it keeps the walls at its back, so what hangs on them
  shows. A tap on a house or a room only flies there.
  At the bottom of the screen are two buttons that keep their corners
  wherever the camera is. On the left, always, Build (`HouseRoomSheet`): a
  card to move a room or a yard thing from, add a room, buy the back field or
  add something to the yard, which from anywhere flies to the kid's own
  house. On the right, while a room of theirs is in focus,
  "Decorate kitchen", the only thing in red. The floors of the open house
  are a short column up the right edge (2, G, B): the one picked is the one
  shown, with those under it shut and lidded and those over it gone. In a
  room of the other house, whose room it is is said at the top. Decorate
  brings a card up over the bottom of the screen (`HouseDecorSheet`) and
  holds the room in focus, seen from where its things face: a tab for each
  of the room's spots, on the first that's still as it came, and under them
  what can go there. Only while the card's up does each spot have a marker
  in the room, which says what goes there (`HouseSpot.symbol`): a white tag
  with a picture and a "+" where nothing's been chosen, a small dot where
  something has. A tab or a marker changes what the card's for, and a tap
  anywhere else puts it away. With no card up, a tap on a thing in the room
  makes it do something (see the family, below); it doesn't bring the card up.
  A room being added or moved is in hand (`HouseStage.hold`): it shows
  where it would stand, with the two walls its things are against, green
  where it can go and red where it can't (and why is said at the top), and
  goes with a finger a metre at a time. The bar then has Cancel, a button
  to turn it a quarter, and in red "Put it here".
- The land a house can have is twenty metres by thirty (`HouseLayout.width`,
  `depth`): the lot, on the street, and behind it the back field, ten metres
  more, which is rough grass until it's bought (`HouseState.land`,
  `HouseCatalog.fieldPrice`; Build asks before it takes the coins). Where
  things stand is measured from the north-west corner of all of it
  (`HouseState.grid` 2); a house kept before there was a field is moved ten
  metres south as it's read.
- Out on the grass go the things of the yard (`HouseCatalog.yard`, in
  `HouseCatalogMore.swift`): a deck, a vegetable patch, a driveway with a car
  on it, a basketball court, a campsite, a trampoline, a playground, a skate
  park, a tree house, a swimming pool and a ball field. Each is placed like a
  room (picked up, dragged, turned) but has no walls, needs no door, only
  goes on the ground, and has a price of its own that doesn't make the next
  room dearer (`HouseShape.yard`, `HouseRoom.coins`). Its first spot is the
  thing itself, which comes with it; its others are what goes on or round it
  (the pool's float, slide and lounger). They're drawn whether the house is
  open or shut. Most are built in code (`HouseYardProps.swift`); cars, the
  half-pipe and the tent are Kenney's models (`HouseItem.Look.model`).
- Seven more rooms are bought like the first ones: a game room (pinball, air
  hockey, a claw machine, a pool table, a racing rig), a home cinema, a
  music room, a library, a workshop, a loft and, for gems, a secret room.
  What's in them that isn't a kit piece is built in `HouseFunProps.swift`.
- Every room indoors can have wallpaper (`HouseItem.Look.paper`, drawn in
  `HousePatterns.swift`) and five more floors, and there are more woods and
  fabrics. Rooms have windows in their north and west walls too, wherever
  nothing in the catalogue stands against that metre (`HouseLayout.windows(behind:)`).
  Outside, as well as the roof, walls and front door, a house chooses its
  fence, a porch, what's planted under the front windows, something by the
  road and in the front garden, how its windows are made (panes, shutters,
  boxes) and which doors it has indoors (`HouseCatalog.outsideMore`,
  `HouseStreetProps.swift`). Through December the roofs have snow on them and
  every door a wreath and lights, and in the second half of October there
  are pumpkins on the step (`HouseSeason`, by the phone's date).
- Whichever house is open has the family in it (`HouseLife.swift`): the
  kids, Mom and Dad, Charlie the greyhound and Pippy the cat. They walk from
  room to room through the doors, up the stairs, out of the front door and
  round to the yard, sit on what can be sat on and stand at what can be
  used, bounce on the trampoline and stand in the pool. Nobody needs
  anything and nothing's kept. A tap on one of them gets a hop and their
  name; a tap on a thing in the room in focus makes it jump and brings
  whoever's nearest over to it (a pet says its name instead, which is theirs
  to give it on the pet's card: `HouseState.names`). Changing a thing is
  only the red button's job now.
- One thing isn't bought: the shelf over the bed (`HouseEarned.swift`), with
  a book for every fifteen words they know by heart in Vocab, a cup for
  every five days they've reached their goal in Math, and how long their
  streak is. What's on it goes up with the house (`HouseState.feats`).
- The houses stand in a neighbourhood after the family's own in Berkeley
  (`HouseTown.swift`): Avalon Ave winding from the turning circle at its west
  end out to Oak Knoll, inside four straight streets (Kelsey, Garber, Oak
  Knoll, Russell), their names painted on them, with trees and hills past
  them. Mom & Dad's house is at the top of the turning circle up a drive:
  ready-made and modest (four rooms on one floor, plainly furnished, no yard:
  the best things are for the kids to unlock in their own houses and be seen
  there first), both of them on the step, and anyone
  can look round it but nobody builds it (`HouseTown.parents`; the stage adds
  it to whatever it's shown). Oscar's lot is west of the circle and
  Sebastian's two doors east of Mom & Dad's, by name (`HouseTown.lots`);
  anyone else (the demo, a parent as themselves) gets the first lot free.
  Five neighbours' houses (shut, nobody's), the big place with the pool and
  Monkey Island Park fill it out, and three lots are bare grass, for buying
  a second house on later (not built yet). Each of the family's lots has
  room behind it for its back field. The camera looks from the
  south-east, so front doors are on the south: houses north of Avalon open
  onto it, those south of it onto Russell. Each house has its fence and
  trees at the back (`HouseLand.swift`) and a path from its door to the
  street. It opens on the kid's own house, open, every time (the parents,
  who have none here, see the family's end of the street: the three houses
  framed together). The house button at the top comes back to it from
  anywhere; the map button pulls back to the whole neighbourhood and, from
  there, goes to the family's end of the street. Their own house is built
  first and the others over the next moments, and a house is only built
  again when it's changed (`HouseStage.show(_:staged:)`). The town drags as far as its edges and pinches in as far as a
  bit of a room.
  While the house is up a drag doesn't slide the menu out. Looking
  at the basement takes the ground away and shows it in earth. Furniture and pets are Kenney's kits; rugs, floors,
  pictures, windows and the odd things are drawn in code (`HouseProps.swift`).
- Two of a room's spots aren't places in it: its Wood and its Fabric, the
  colour of every wooden and every upholstered thing in the room. The kit's
  parts are named for what they're made of ("wood", "carpet", "lamp"), and
  `HouseProps.finish` gives a thing's parts the room's materials.
- The outside of the house is theirs too (`HouseCatalog.outside`, kept like a
  room's spots under "outside.roof" and so on): the roof's colour and shape,
  what the walls are clad in, the front door, something on the roof and
  something on the lawn. With their house in view and no room in focus the
  red button is "Decorate outside", and while its card's up the house stays
  shut (`HouseStage.shut`) so the roof's there to see.
- The street keeps the phone's time of day (`HouseSky.swift`): the sun low
  and orange about sunrise and sunset (earlier in winter, by the day of the
  year), and at night a bluer, dimmer light, the lamps in the open house on
  (each lighting only its own room, by `categoryBitMask`), the windows of a
  shut house lit, and the night through the windows inside.
- The house goes to `/tuttles/api/house/sync` whole, newest wins, and the
  street comes back and is kept, so the other house shows with no connection.
  The parents see the street and each purse, from the house row of the
  dashboard (`--house` in the parents' view opens there).
- For the simulator, with `--demo --house`: `--house-coins 50000` and
  `--house-gems 40` fill the purse, `--house-room den` opens on a room,
  `--house-add kitchen` opens on choosing where that room goes,
  `--house-floor 0` shows the house up to that floor,
  `--house-fill 0` gives every room with each spot's first thing in it (`2`:
  its third), `--house-decorate` with a room opens its card, `--house-outside` the card
  for the outside,
  `--house-hour 21.5` makes it half past nine at night, and `--house-sizes`
  prints each kit model's size. (`--house-fill` also gives the back field and
  every yard thing there's room for.) `--house-date 12-20` makes it that day
  of the year, for the snow and the pumpkins; `--house-feats 9` puts nine
  days' worth on the shelf over the bed; `--house-at parents` flies to a
  house (`me` for their own) and `--house-far 40`, `--house-quarters 2`,
  `--house-east 4`, `--house-south -6` say where from; and
  `--house-gallery 0` sets out everything built in code or from the newer
  packs, eighteen to a page with their names (`99`: Charlie and Pippy). A
  new install draws nothing for ten seconds or so the first time, while the
  simulator works out how to draw it.

## Tuttles (Mac)

Tuttles at a desk, for the family Mac mini (scheme `TuttlesMac`), where each
kid and each parent has a login. Everything the iPhone app does except the
camera and voice (push to talk and calls): homework comes in by dragging it
onto the chat, pasting it (⌘V with a screenshot, a picture, a PDF or a file on
the clipboard) or the + beside the message box.

- One window: a sidebar where the phone has its slide-out menu (New chat,
  Classes, Study, the chats, and who's signed in), and what's open beside it.
  A parent switches between their own view and each kid's from the account
  menu at the foot of the sidebar, as on the phone.
- Return sends and Shift-Return starts a new line; ⌘N is a new chat. In a
  quiz, with nothing typed, 1 to 4 pick an answer.
- Vocab, Math and the house are the phone's own (`Shared/Math`, `Shared/House`,
  drawn through `Shared/GamePlatform.swift`, which gives the UIKit calls they
  were written with to AppKit on the Mac). A Math run takes the whole window,
  the sidebar sliding away until it's over, with the menus and cards in a
  column down the middle: the arrows or W A S D (or a sweep of two fingers on
  the trackpad, or a drag) are the swipes, Space jumps, 1 to 4 or A to D
  answer, Return goes on and Esc pauses. In the town a drag or two fingers
  move it, a pinch or the mouse's wheel brings it closer, and turning two
  fingers or a right-drag turns it; doing up a room is a panel down the
  window's right, so the room stays in view and can still be clicked.
- A kid plays on the phone and the Mac both, so the house is never one copy
  over another: each device keeps what it did since it last got through
  (`HouseOp`), and when the website's house has moved on meanwhile it does it
  all again on top of that one (`HouseStore.sync`), each thing checked as it
  was the first time (a key paid once, coins spent once). Math's saved
  wallet is put together the same way (`MathStore.Wallet.merged`), and the
  day's 20 questions count what was answered on both (the website's
  `today`).
- The look is Liquid Glass on a mesh of the icon's red and warm paper
  (`MacStyle.swift`): the sidebar, the message box, the student's bubbles and
  the cards are glass; the tutor's replies sit straight on the backdrop, down
  a column in the middle, a size up from the Mac's usual text.
- Sign-in is each login's own (kept in a file in that account, see
  `MasonKit/Session.swift`), so one copy in Applications serves everyone.
- `scripts/release-mac.sh Tuttles` signs a build with the family Developer ID, has
  Apple notarize it, and publishes it to family.mason.io/install/tuttles
  (`app-builds/tuttles-mac/latest.json`). Installed copies show an
  **Update Tuttles** button in the sidebar when there's a newer one
  (`MacUpdateButton.swift`, over MasonKit's `MacUpdate`): it downloads the
  build, checks it's signed by the family account and newer, swaps it in and
  reopens. Its one-time setup (the certificate and the notarization sign-in)
  is at the top of the script.
- For seeing the games at a Mac window's shape with someone at the Mac (debug
  builds): `--render-run=<file.png>` and `--render-town=<file.png>`, with
  `--render-size=1440x900` and `--render-at=<seconds>`, draw the scene
  straight into a picture with no window and quit (`DebugRender.swift`).
  `--demo --render-dashboard=<file.png>` does the same for the Parent
  Dashboard on the demo's numbers.
- For trying it out (debug builds): `--demo` runs on canned chats with no
  sign-in; `--open=<n>`, `--class=<id>`, `--study` and `--classes` open
  somewhere; `--dark` is the dark look; `-tuttles.viewer.demo parent` is the
  parent view. `--snapshot=<file.png>` writes a picture of the window a few seconds in
  and quits, without coming to the front (`--snapshot-after=<seconds>`), after
  typing `--keys=<text>` or clicking `--click=<x>,<y>` if given
  (`DebugSnapshot.swift`). Values ride on the flag with an `=`: the Mac takes a
  bare word after a flag for a file to open, and opens no window.

## Workouts

The website's Workouts (`src/app/(workouts)`), for the gym. Bundle id and URL
scheme `io.mason.workouts`; open to everyone in the family, each member seeing
their own. Three tabs: Upcoming, PRs, History.

- Upcoming is where it opens: today's workout first in the list, then
  what's coming, each a tap from logging. Today's is not opened until it's
  tapped, so a day skipped leaves no session behind. Swiping a row away
  (or Delete in a workout's menu) deletes it from the calendar too, Google
  Calendar included, through `/workouts/api/delete`; it's hidden at once and
  the delete is sent when there's signal. Workouts from before today
  that were opened and never marked done are in History, marked unfinished.
  How often you've trained lately sits above the records on PRs.
- A workout open to log is a glass card per block, a
  field for every set (already filled with what was written, so doing it as
  written needs no typing), each lift's best estimated 1RM with the load that
  matches today's reps, a benchmark's earlier attempts, the block's result, how
  the day felt, notes, and Mark done. Done folds it into a recap; Edit in the ⋯
  menu opens the fields again.
- The rules are the website's, ported in `Workouts/App/WorkoutRules.swift`
  (formatting, Epley estimates, which workout is today's, the recap, the
  progress roll-ups) and tested against the same cases as
  `scripts/verify-workout-math.mts`; keep the two in step.
- Reads come straight from Supabase under the member's sign-in
  (`WorkoutStore.swift`, the queries of `src/lib/workouts/queries.ts`). Edits
  queue on disk and go when there's signal, oldest first (`WorkoutWrites.swift`),
  and the last screens seen are kept, so it opens and logs in a gym with none.
- Opening a workout from the calendar goes through the website
  (`/workouts/api/open`, with the phone's access token), which holds the model
  key that structures it. A workout that came back unstructured is tried again
  the same way.
- That structuring is the slow part, so on each load the app sends the
  workouts coming up to `/workouts/api/prepare`, one at a time in the
  background. The website keeps each parse by the text's hash
  (`workout_parses`) and the open picks it up. Nothing is opened ahead: an
  opened workout's prescribed loads count toward estimated maxes whether or
  not it was done, so a skipped one must not become a session.
- Still on the website only: logging a workout that isn't on the calendar,
  editing or re-importing a workout's movements, the movement library, and
  sending to WHOOP (the recap says where that stands).
- The look is Liquid Glass on a mesh of the icon's clay and paper
  (`WorkoutStyle.swift`), warmer with a workout open and sage once it's done.
- `--demo` runs on a made-up training block with no sign-in, for the simulator;
  `--demo-done` has today's workout already done, `--tab <upcoming|prs|history>`
  opens on a tab, and `--website <url>` points opening at another server.

## Calendar

The family calendar (`src/app/(calendar)`), for everyone's phone. Bundle id and
URL scheme `io.mason.calendar`; the scheme is `Calendar` and the module
`FamilyCalendar`, so it doesn't shadow Foundation's `Calendar`. Plan:
`docs/plans/2026-11-18-001-feat-ios-calendar-app-plan.md`.

- Two views, switched from the floating bar's menu: **Day**, a time grid with a
  column per family member, and **Schedule**, one list day after day. The top
  bar's week strip moves between days; its title drops open a month grid.
- In Day the signed-in member's column is first and wide, with full cards.
  Everyone else is a narrow pin line with their photo at each event's start
  (tap for a peek card, tap that for the event), or thin blocks if Settings
  says so. An event someone is only going along to is a fainter line with a
  small ring in their column, so one event doesn't read as two. Long-press empty grid to place a new event in that person's column.
- A trip is drawn in its own time. A day where most of the signed-in member's
  placed events are in another timezone (`calendar_events.location_time_zone`,
  filled by the website's drive-time pass from the geocoded coordinates) is a
  day away: its grid, cards, event sheet and time wheels are in that zone, under
  a "Costa Rica time · 2h ahead" note. Empty days inside a trip count too. The
  day's own note is about home, not the phone: a day drawn in a clock that
  isn't the family's at home (`CalendarRules.familyZone`, the website's
  `FAMILY_TZ`) carries it, so on the trip its days still say "Costa Rica time"
  and the days back home, drawn in home time, say nothing (`Board.zoneNote`).
  The rule for which days are away is `CalendarRules.awayZones`; `--demo` has a
  trip 12 days out.
- The rules are the website's, ported in `Calendar/Shared/CalendarRules.swift`
  and `CalendarBoard.swift` (which day an event is on, which rows are one
  shared event, what's hidden, lanes, conflicts, duty chips, the calendar
  label) and tested in `Calendar/Tests`; keep them in step with
  `src/lib/calendar/calendar-utils.ts`, `grid-layout.ts`, `conflicts.ts`,
  `recurrence.ts` and the `display` function in `calendar-client.tsx`.
- It opens on a local copy (a file per member in Application Support: members,
  sources, events from 60 days back to 180 ahead, going, duties) and reads the
  rest straight from Supabase under the member's sign-in. On opening it asks
  the website for its light sync, then reads again.
- Every change goes through the website (`/calendar/api/<action>`, with the
  phone's access token), which runs the same mutations as the website's own
  actions: writing back to Google, drive blocks, TeamSnap. Every change shows
  at once: the event card closes on its ✓ and the website hears in the
  background, a part at a time (the event's fields, a move to another
  calendar, who's going, the RSVP, each drive). A part it refuses or can't be
  reached for is put back and a banner says why; the rest stands. A new event sits under an id made up on the phone until
  the website's row for it has been read. Nothing queues across launches.
  Every family member can make changes, kids included.
- An event opens as one card (`iPhone/EventCard.swift`), which is also how a
  new one is made: there's no separate form. Every row is the thing and the
  way to change it (title, time, all-day, repeat, location, who's going and
  whose calendar it's on, the TeamSnap RSVP, drop-off and pick-up, notes), and
  all of it sits in a draft (`CardDraft`) until the ✓. ✕ or a swipe down with
  changes asks before dropping them. The card is as tall as what's on it. An
  event that can't be edited here (TeamSnap's, a feed's) shows its fields as
  plain words with the family's rows still live. If the calendar is read
  again under an open card, what was changed there stays and the rest
  follows (`CardDraft.rebased`).
- Repeating: a Google event can be made to repeat (every day, weekday, week,
  2 weeks, month, year, with an optional last day), and a rule made in Google
  Calendar that those can't say is kept as it is. Saving an edit to a
  repeating event asks: this one only, or all of them. A change to the rule
  is always to all; "Doesn't repeat" keeps this one and removes the rest.
  Who's going, the RSVP and drives are always the one occurrence's, and so is
  a move to another calendar.
- An invite someone outside the family sent is theirs: a parent whose calendar
  it's on taps their own face to decline it (that one occurrence) or accept it
  again (`CardDraft.inviteGoing`, `Board.answersInvite`), and it can't move to
  another calendar, which would decline it and leave the guests with a copy
  (`CalendarRules.isOutsideInvite`; the website refuses it too). Deleting one
  says that it declines.
- Deleting a repeating event asks the same question. On the website
  the series is changed on Google and its rows mirrored again
  (`mirrorSeries` in `src/lib/calendar/mutations.ts`), each occurrence
  keeping its row so going and drives survive.
- Not here yet: the team's availability roster, and the "pending" drive
  blocks the website draws between a duty tap and the server catching up; the
  app reads again a few seconds after a change, which is when the real ones
  arrive.
- **People from outside the family** (`iPhone/GuestViews.swift`; the faces,
  chips, the 👥 mark and the Contacts search are shared with the Mac's, in
  `Shared/GuestFaces.swift`, and the Mac section below has the whole of it).
  Under the family's faces in "Who's going", a chip per guest with their
  answer; holding one emails them, copies the address or removes them.
  **+ Invite** opens a card like the location's: people invited before, then
  Contacts (asked the first time; all of them or the ones picked), or an
  address as typed. Day's cards and Schedule's rows show 👥 and how many
  haven't said no on the family's own events.
- Touch and hold an event to hide it from your own view (`iPhone/Hiding.swift`):
  nobody else's calendar changes. A Google repeating event offers every
  occurrence or just this one; anything else is hidden one at a time. A hidden
  series still shows on a day you're going or driving, and one on your own
  calendar can only be hidden an occurrence at a time; "just this one" always
  holds. Drive blocks go with their event. A note with Undo follows, and
  Settings › Hidden events lists them with a way back. Hides are the member's
  own rows in `calendar_event_hides`, written straight to Supabase (the one
  change that doesn't go through the website), kept in the local copy so the
  widget leaves them out too. The Mac reads them too; the website doesn't yet.
- **Trips** (`iPhone/TripPage.swift`; the rules and words are shared with the
  Mac's, in `Shared/Trips.swift` and `Shared/TripFormat.swift`; the Mac
  section below has the whole of it).
  - **The band.** On a day of one of your trips, it sits under the week strip
    ("Costa Rica · Day 4 of 7", tonight's bed, "4 to book"). A tap opens the
    trip's page. The trip's days carry a short olive bar under their date.
    On a day the calendar suggests a trip for, the band offers it.
  - **Up Next**: the tray in the top bar (`iPhone/StarredPage.swift`) opens
    the Mac sidebar's lists on the phone, and carries an amber badge with
    how many conflicts there are. **Conflicts** come first: the clashes on
    your calendar and the kids' in the next 30 days ("CrossFit & Dentist",
    the day and the time they share, Tight ones too) and the events you've
    flagged, however far ahead. A tap goes to that day with the time in
    view, to sort it out there; a swipe keeps both, or unflags. Then
    **Starred**: the events you've starred and the trips you're going on,
    however far ahead, each with its icon, its date and a countdown, the
    face of whoever's it is on someone else's event and what's left to book
    on a trip. A tap on an event goes to its day with its card open, on a
    trip opens its page; a tap on the icon picks another; a swipe unstars.
    The suggested trips are listed under it, and + makes a new trip.
  - **Starring** on the phone: Star in an event's long-press menu (then
    Change Icon…), the star at the top right of its card (a new event is
    starred when it's added), or the star on a trip's page. A starred event
    has a small star before its title in Day, Schedule and the peek.
  - **Icons** are the Mac's (the Mac section below): the trip's page has its
    icon by its name (a tap picks another), its form an Icon row, and its
    band the icon in place of the suitcase.
  - **A trip's page.**
    - What's still to book, each with *Sort Out*: attach an event from the
      calendar, add a flight or stay, *We're Driving*, *Staying with Family*,
      or *Mark Booked*.
    - Day by day: bookings with their confirmation codes (a tap copies one),
      the travelers' events, and where everyone sleeps that night.
    - The trip's own list.
  - **The forms** for a trip and a booking are native forms in a sheet, with
    each time in its own place's clock.
- **Travel time**, as on the Mac (the Mac section below has the rules):
  in Day, a band before and after each of the member's away events (the
  drive there and home, or straight on from the one before), and a dotted
  tail on the family's pins and thin blocks. Drop-offs and pick-ups, and the
  drives fused onto an event the member's going to, are drawn the same way
  (`iPhone/TravelStyle.swift`, shared with the Mac and the widget), not as
  arrows. An event's card has a car row and its long-press menu Travel Time:
  Auto, None, 15 to 60 minutes, There and Back or There Only. Schedule has
  the applet's "Leave" line above the member's own away events ("3:35 PM ·
  Leave · 12 min drive", `ScheduleRow`), and the widget's grid
  has the bands too. Settings › *Show travel time* is the member's, shared
  with the Mac. Tight conflicts are in Up Next's Conflicts.
- Settings are this phone's: who shows and in what order, pins or blocks, the
  view it opens on, hidden events. Travel time's switch is the member's
  (above). Calendar setup stays on the website.
- Released like Tuttles: `scripts/release.sh Calendar --adhoc-only` publishes
  to family.mason.io/install/calendar and installed copies show the update
  banner. Each phone must be registered on the developer account first.
- **The time between** (Settings › *Show time between events*, on unless
  switched off): Schedule and the widget list a day as the signed-in member's
  own events and the time between them, the way the Mac's menubar applet does
  (`Shared/Rundown.swift`; the Mac section below has the rules). In Schedule
  (`iPhone/TimeBetween.swift`) only the member's events are rows; the time
  between is one grey line, a clock and its length and who in the family has
  what on in it, "1h 35m (J: Surfing, S+O: School)", that a tap opens into
  those events. Today's is tinted where the member is now, with how long is
  left of an event or how long they're free ("1h 4m free"), and what's been folds into an
  *Earlier* line. A day with nothing of the member's lists the family's
  events as they are. Off, Schedule lists every event as it used to.
- A large home screen widget (`Calendar/Widgets`, target `CalendarWidgets`)
  shows the same list from now on (tomorrow's once nothing is left today),
  as many lines as fit. A widget can't be tapped open, so the family's events
  get lines of their own when there's room and are named on the gap's line
  when there isn't; where the member is now reads "1h 4m free", counted to
  the minute because the widget's timeline has an entry for each of the next
  120 minutes (the calendar laid out once, each minute read from that), and
  an event in progress has a bar that fills by itself. An event the member
  travels to has the applet's "Leave" line above it. With the
  setting off it's the Day view in small: eight hours from an hour before now,
  the phone's own member in the wide column and the family as pin lines.
  Tapping an event opens it in the app (`io.mason.calendar://event/<id>`). Its
  view and model are in `Calendar/WidgetShared`, built into the app too so
  `--widget` can show it in the simulator. The app and widget share the
  calendar's local copy, members' photos and Settings › People through the app
  group `group.io.mason.calendar` (`Shared/CalendarShared.swift`); the widget
  also reads the calendar itself every half hour with the shared sign-in, so
  it keeps up when the app hasn't been opened.
- The peek card opens on a tap or a swipe up, and goes away on a swipe down.
- Google won't let an event it made from an email (a flight, a booking) be
  edited or given guests. When it refuses, the app asks whether to replace the
  event with a copy that can be: the website makes the copy on the same
  calendar, deletes the original (`convert`), and the refused change is then
  made. An event that moves to another member's calendar keeps whoever had it
  as going.
- `Calendar/Shared` has no UIKit: the Mac app (`Calendar/Mac`, below) is built
  on it too, as is the look in `iPhone/CalendarStyle.swift`.
- `--demo` runs on a made-up family week with no sign-in, for the simulator;
  `--me <first name>` chooses whose phone it is, `--view <day|schedule>` the
  view, `--widget` shows the widget's view at its size, `--now 14:45` pretends
  it's that time of day, and `--website <url>` points changes at another server.

## Calendar (Mac)

The family calendar at a desk (scheme `CalendarMac`, `Calendar/Mac`): a window
and a menubar applet, one app, on the phone's `Calendar/Shared` (the same local
copy, rules and changes through the website). It's **Family Calendar** on disk,
so it doesn't sit beside Apple's Calendar under the same name; the bundle id
and URL scheme are the phone's, `io.mason.calendar`. Built for Andrew's Mac for
now, unsigned like Todos, though nothing in it assumes whose Mac it is: "me"
is whoever signs in.

- **One app, two faces.** ⌘Q (or Quit from the Dock) takes the window and the
  Dock icon away and leaves the menubar item; opening the app again brings the
  window back at once. *Quit Completely* (⌥⌘Q, or the applet's gear) stops
  both. It starts at login as the menubar item alone, once it's in
  Applications (`LoginItem`; Settings has the switch). Logging out or shutting
  down quits it for real. The window and the applet share one `CalendarStore`,
  so a change in one shows in the other at once.
- **The applet** (`AppletController.swift`, `Applet.swift`) drops from the
  menubar icon, a calendar leaf with today's date, on a click or ⌃⌥Space from
  any app (`Hotkey`, in `CalendarMacApp.swift`). It's a panel that takes the
  keyboard without bringing the app forward, so the window doesn't jump in
  front of what you were doing. Escape, or a click anywhere else, puts it away.
  - It opens with the cursor in **a line to type a new event in**: "Dinner
    with Jenny at Zuni sat 7-9pm", "Dentist for Oscar tue 3:30pm", "Piano
    every tuesday 4pm until dec 15". The line is read on the Mac as it's typed
    (`Shared/QuickEntry.swift`, whose comment lists what it understands) and
    the event takes shape under it; Return adds it, *Details…* opens it as a
    card first. What it doesn't understand stays in the title.
  - Under that, **this week**, to pick a day from; the month's name drops the
    whole month open, as on the phone. ← and → move a day while nothing's
    typed (after that they're the line's); ⌘[ and ⌘] move one at any time,
    and ⌘T is today. With a card open those keys are the card's.
  - Then **the day as a list** (`Shared/Agenda.swift`). The left column holds
    only the signed-in member's own times: their events (on their calendar, or
    they're going or driving) are full rows. One they travel to (their own
    drive to it, or its travel time) has **when to leave** on a line of its
    own above it, "5:02pm · Leave · 28 min drive": the time in bold where an
    event's goes, on a dotted bar that runs down into the event's, so the
    time to act on is the one in the column. Everyone else's are one line each in that person's colour, the
    time in brackets after the words and their faces down the right; the same
    thing at the same time for several people (two kids at one school) is one
    line.
  - With no day picked it's **today until nothing is left today**: anything
    still to come holds it, the family's included; all-day events don't. Then
    it's tomorrow, in a tinted panel with hollow bars so it reads as not yet.
  - A click on an event opens **its card beside the applet**, the whole of
    it, to change in place.
  - One of your own events on a call (Zoom, Meet, Teams… anything with a
    join link) has a **Join** button on its row until it's over: pale until
    ten minutes before the start, then filled. A click opens the link and
    closes the applet.
  - **The time between** (an experiment, on by default; *Show Time Between
    Events* in the applet's gear switches back to the plain list). The day is
    the member's stops and the gaps between them (`Shared/Rundown.swift`,
    whose comment has the rules). A gap is one grey line: a clock, how long
    it is, and who in the family has what on in it, "1h 35m (J: Surfing,
    S+O: School)"; a click opens that into the events themselves, each a
    line to open, and another closes it. The day's two ends read "Before" and
    "Later". An event the member only drives for isn't a stop; its drop-off
    and pick-up are, and the event sits in the gap between them. Where the
    member is now is tinted olive (not the now line's red, which read as an
    error in a list): a stop shows how far through it they are and how long
    is left, a gap says "1h 20m free", and after the last stop it's "Done
    for today". There's no time down the left of a gap: that column is for
    events. What's been today folds into an *Earlier* line, so the list
    starts at now.
- **The window** (`WindowRoot.swift`, `WindowGrid.swift`) opens on **Week**;
  **Day** is the other view. Both are read from the signed-in member's side:
  only their events are cards.
  - In Week the rest of the family are thin lines down the right of each day,
    a lane each: solid for their own event, hollow when they're going along to
    someone else's. An event that's already one of the member's own cards
    (theirs that someone's going to, or someone's that they are) has no line:
    the faces on the card say who. The pointer over a line says what it is; a
    click opens it.
  - In Day they're the website's Day view: a pin each with a face at each
    start, and the event's name beside the pins where there's room.
  - **Dragging**: across empty grid draws a new event (a double-click makes an
    hour); a card moves to another time or day; its lower edge changes when it
    ends. A repeating event asks first: this one or all of them. Events that
    can't be edited here (TeamSnap's, a feed's, drives) don't move.
  - The month's name in the toolbar opens the month to jump by. T is today,
    ← and → move a week or a day, W and D switch views, ⌘N is a new event.
  - A day drawn in a clock that isn't the family's at home says so beside its
    date ("Costa Rica" in Week, "Costa Rica time · 2h ahead" in Day). A day in
    home time says nothing, wherever the Mac is (`Board.zoneNote`, which the
    phone reads too; home is `CalendarRules.familyZone`).
- **Trips** (`TripViews.swift`, rules in `Shared/Trips.swift`, plan
  `docs/plans/2026-11-28-001-feat-calendar-trips-plan.md`). A trip is a
  named stretch of days with its travelers, the flights, stays, cars and
  drives that get them there, house them and bring them home (each usually
  an event on the calendar, with details the event doesn't carry), and a
  list of its own.
  - **Slots.** Every traveler needs a way there, a bed every night, a way
    on from one stay to the next and a way home. Anything not booked is
    "still to book", per person. A piece can be planned but not booked, and
    one tap says "We're driving" or "Staying with family".
  - **Where it shows.** A band across the trip's days in the week's header
    ("5 to book"), which opens the trip in a side panel. The trips you're
    going on are in the sidebar's Starred list (⇧⌘T), and the ones the
    calendar suggests are in Needs a response.
    The applet has a line for the trip you're on ("Day 2 of 7 · Costa Rica ·
    2:10 PM (12:10 PM home)") or one within two weeks with things to book.
  - **Suggestions.** The calendar suggests trips from your days away, from
    all-day events of two days or more, and from a flight out with one back.
  - **Time zones.** A trip's days are drawn in the zone where you sleep that
    night, home's included, which beats the guess for those days.
  - **Attaching an event.** From the panel, this reads the event's words
    for the kind, flight number, airports, confirmation code, address and
    phone (`TripPrefill`), for you to check.
  - **Storage.** Trips are written straight to Supabase (`calendar_trips`,
    `_pieces`, `_items`, `_dismissals`; migration 00232), as hides are.
  - **Picture without opening anything.** `--render-trip <name> <folder>`
    draws a trip's panel, the sidebar, its band and the applet's line into
    that folder without opening anything. `--trip <name>` opens a trip's
    panel at launch, and `--trips` drops the list open.
- **Right-click menus** (`ContextMenus.swift`) are the same wherever a thing
  is drawn. An event, anywhere (a card, a family line or pin, an all-day chip
  or bar, a row in the applet, an event listed in a trip): Open, Star, Join,
  Open in Maps, Show its trip, the RSVP or who's going, Copy (its words to the
  clipboard, and the event to paste), Copy Link and Address, Duplicate, Hide,
  Delete…. A drive's menu is its event's, less what would change it. A day
  (empty grid, which knows the half hour under the pointer, a day's name, the
  sidebar's and the applet's month): New Event there, Paste the copied event
  there, Show the Day or its Week, Go to Today. A trip's band or row: Open,
  Star, Edit, Add to the Plan, Go to its first day, Copy, Delete Trip…; a suggested
  one's: Show Why, Make a Trip, Not a Trip. A trip's bookings, open slots
  (Sort Out's choices) and list items have theirs too, as do Settings' people
  and hidden events. Nothing a menu can't undo happens at once: Delete goes
  at once with Undo offered when Undo brings the event back; Delete… (a
  repeating event, someone else's invite, outside guests) opens the event's
  card with its delete in the header; and Delete Trip… asks.
  Pasting a TeamSnap or feed event puts the copy on your own calendar; a copy
  doesn't repeat and has no RSVP or drives.
- **Picking out events** (`Selection.swift`), as in Calendar and the Finder.
  A click picks an event out and opens its card, and it stays picked out (a
  solid fill and white words; a ring on what's solid already; a thicker line
  or ringed face for the family's) once the card goes. ⌘- or ⇧-click adds an
  event or takes it away, with no card; a click on empty grid, Esc, or going
  to another week picks out nothing, and ⌘A picks out all your events in
  view. A right-click on one of several picked out is their menu: Star or
  Unstar, Copy, Duplicate, Hide, Select None, Delete N Events…. Dragging one
  moves them all by as much (asking once "this one or all" when any repeat).
  ⌫ deletes after asking (this one or the whole series, and which can't be
  deleted here), ⌘C copies, and ⌘D duplicates. Copied together, they paste
  together: the earliest where you paste, the rest keeping their days and
  times after it. A drive is picked out as its event.
- **Waiting on you** (`SidebarPending.swift`, rules in `Shared/Pending.swift`).
  Under the sidebar's month, two lists, each gone when it's empty:
  - **Needs a response**: Google invites to you that you haven't answered
    (however far ahead), the kids' TeamSnap events with no RSVP in the
    next two weeks, and the trips the calendar suggests ("Tahoe with the
    Lees?", with Make Trip and Not a Trip under it). A row opens the event's card off itself, as a trip's
    row does; Accept / Maybe / Decline (or Going / Maybe / Not Going) are
    glass buttons under it, the yes in olive. A right-click is the event's menu. The website's `respond` action writes your answer to your
    copy on Google, which tells the organizer (`src/lib/calendar/invites.ts`).
  - **Conflicts**: the clashes on your calendar and the kids' in the next 30
    days, one line a pair ("CrossFit & Dentist", then the day and the time
    they share). A click takes the window to that day, scrolled to the clash,
    to sort out on the calendar. A pair goes from the list the moment one
    side is not going, declined, hidden or deleted, before the board is
    worked out again. A right-click opens either event or keeps both: **Keep Both** stores the pair in
    `calendar_conflict_keeps` (migration 00233), the family's, so it stops
    warning on the website and the phone too, until one of the two moves. A
    declined invite never clashes.
  - **Tight** ones too, with travel time on: two of a person's events with
    less time between them than the drive ("Tight · Wed, Dec 2 · 22 min
    drive, 15 min"). Keep Both works the same.
  - **Flagged** events too, however far ahead, in date order with the
    clashes: your own ⚠️ on an event you have to deal with and can't yet,
    for whatever reason (`Shared/Flags.swift`, `calendar_flags`, migration
    00245). Yours alone, as stars are; any event you can see; one occurrence
    of a repeating event. Flag / Unflag in every event's right-click menu, the
    ⚠️ button in its card (⇧⌘F with it open), and on the phone its long-press
    menu and the ⚠️ by its card's star. It's drawn as a clash's ⚠️ wherever
    that is (the window, the applet, the phone, the widget), and it stays
    when the event moves. A row goes to the day with the card open off it;
    it leaves when you unflag it or the event is over.
  - `--render-sidebar <file.png>` draws the sidebar into a picture and quits,
    opening nothing (`--demo --me andrew` has an invite, a clash and two
    starred events).
- **Starred** (`SidebarStarred.swift`, rules in `Shared/Stars.swift`). The
  big days you've flagged (a recital, the ISEE test), listed at the bottom
  of the sidebar with the trips you're going on, however far ahead, each
  with its date and a countdown ("in 8 days", "in 3 weeks"). A row has its
  icon, and on the right the face of whoever's it is for someone else's
  event, or what's still to book for a trip. A click goes to its day with
  its card open off the row. An event leaves once it's over; a trip once
  its last day is.
  - **Starring.** Right-click any event you can see, the kids' included, and
    choose Star; or the star in an event's card (⇧⌘L with it open), which
    on a new event stars it when it's added; or `*` (or "starred") in the
    applet's line. A repeating event's star is on that one day.
  - **Trips** are starred for whoever's going, with no row stored, so
    someone added later gets it too. Unstarring one (its menu, or the star
    in its card) sticks; anyone not going can star it as well.
  - **On the calendar** a starred event has a small star before its title
    (cards, chips, bars, the applet), and a family member's line has a tiny
    one on top. The colours don't change.
  - **Storage.** Each member's own rows in `calendar_stars` (migration
    00234), written straight to Supabase as hides are. An event's star is
    under its Google id (one occurrence of a repeating event has its own),
    else its row's id; one made with a new event moves onto the Google id
    once there is one. The iPhone has them too (its Starred list, above).
  - **Icons** (`IconPicker.swift`, the list and the guessing in
    `Shared/Icons.swift`). About 130 SF Symbols in 8 groups, drawn in olive.
    Nobody has to pick one: an icon is guessed from the title by whole words
    ("Big Sky Skiing" skis, "Kona Village / Spring Break" a beach umbrella,
    "Andrew's Recital" a music note), a word that says what it is beating a
    generic one ("Flight to Maui" is the beach), a trip's only from Travel
    and Outdoors. With no guess it's the star or the suitcase. To pick one:
    click a row's icon, Change Icon… in a starred event's or a trip's
    right-click menu, or the Icon well in New and Edit Trip; the picker's
    search takes plain words ("ski", "bday"), and Use Guess goes back. A
    trip's band shows its icon too; cards and the applet keep the plain star.
    Icons are the family's, not each member's: `calendar_trips.icon` and
    `calendar_event_icons` (migration 00235), stored by the list's ids. An
    event's is on that one occurrence and moves onto the Google id as a star
    does. The iPhone has them on its Starred list, trip pages and bands.
- **Travel time** (`TravelViews.swift`, rules in `Shared/Travel.swift`,
  migration 00241). Every timed event away from home gets a band before it
  (the drive there) and after it (the drive home), for everyone shown: beside
  the member's own cards, and as a dotted tail on the family's lines and
  pins. Only the apps draw it; nothing goes to Google.
  - **One look for all travel** (`TravelStrip`): a pale band of the event's
    colour with a dotted bar down its left where a card has a solid one
    (being there is solid, getting there dotted) and a car with the time.
    The member's drop-offs and pick-ups, and the drives fused onto an event
    they're going to, are drawn the same way, a touch stronger.
  - **The times** are the website's home-to-event drive times
    (`calendar_events.drive_minutes`). An event with none worked out yet
    gets no band; neither do calls, events at home, all-day events or a leg
    a drop-off or pick-up block already drives.
  - **Straight on.** One person's two away events too close together to go
    home in between get one band between them, the drive from one place to
    the other ("7 min from Lunch with Sam"). The website's sync tick works
    those out for the next two weeks (`src/lib/calendar/drive-legs.ts`,
    `calendar_drive_legs`); until it has, the two home bands stand.
  - **By hand.** Right-click an event › Travel Time, or the car row in its
    card: Auto, None (the neighbours') or 15 to 60 minutes, and There and
    Back or There Only (a lesson someone else brings them home from: no
    band after it, and no Tight warning about getting home). Saved at once
    in `calendar_event_travel` (migration 00242 adds `one_way`), the
    family's. A repeating event's is every occurrence's.
  - **Tight conflicts** in the sidebar's Conflicts (above).
  - **The applet** has a "Leave" line above the member's own event with
    travel time, as it does for a drive (above); the stop starts then, so
    the gap before it is the time until they leave.
  - **The switch** is Settings › Travel time, on unless switched off. It's
    the member's (`calendar_member_settings`), not this Mac's, so the iPhone
    follows it (above).
  - `--render-week <folder>` draws this week, today and the sidebar into
    pictures and quits, opening nothing (`--no-travel` with it off).
- **People from outside the family** (`GuestViews.swift`, rules in
  `Shared/CalendarRules.swift`, the website's in `src/lib/calendar/guest-list.ts`
  and `guests.ts`). On one of the family's own events (theirs on Google, or a
  TeamSnap or school event the website puts there), **+ Invite** under the
  family's faces in "Who's going" takes a name or an email: it suggests people
  invited to the family's events before, then Mac Contacts (asked for the
  first time the field opens). Each guest is a chip with their answer (✓, ?,
  ✕ and struck through, or nothing yet); a right-click emails, copies the
  address or removes them. When the card closes, the website's `guests` action puts them on
  the Google event and Google emails the invite (or the cancellation) from the
  calendar of whoever's event it is, a kid's included; the card says whose. A
  repeating event asks: this one or all of them. On the grid, an event with
  guests from outside shows 👥 and how many haven't said no (just 👥 when it's
  narrow, faded when they all have), and the pointer names them. An invite
  someone else sent shows its organizer first ("organizer"), then the first
  six guests and "+N more", and nothing on the grid. It takes **+ Invite** too
  when its organizer lets guests invite (Google's `guestsCanInviteOthers`,
  synced into `calendar_events.guests_can_invite`, migration 00239), as Google
  Calendar's "Add Invitees": the invite goes from your own copy, and only the
  organizer can take anyone off. `--render-guests <folder>` draws the
  grid's cards and the chips into pictures without opening anything. The
  phone has it too (above); the website doesn't yet.
- **The event card** (`EventCardMac.swift`) is the phone's, row for row, in a
  popover off whatever was clicked (or beside the applet): a draft until its ✓
  (⌘Return; Return in a new event's title). Its star (⇧⌘L) stars it at once. What it asks (discard, this one or
  all) it asks in the card itself, so it's the same in both places. Its trash
  deletes at once when Undo can bring the event back, with "Deleted … Undo"
  at the foot of the window or applet for a few seconds (⌘Z too). An event
  that repeats, is someone else's invite or has outside guests asks first:
  the trash turns into a red Delete (Delete This One / Delete All) in the
  card's header, and ✕, Escape or a click elsewhere backs out
  (`CalendarStore.deleteAsks`).
- A right-click on an event hides it from your own view, as a long-press does
  on the phone; Settings lists what's hidden. Settings are this Mac's: who
  shows and in what order, hidden events, starting at login.
- The look is the phone's: flat warm paper for the calendar, Liquid Glass for
  what floats over it (the toolbar, the applet, the card, the peek).
- Not here yet: search, weather, alerts before events, a Schedule list in the
  window (the applet is one), and the team's availability roster.
- To put it on another Mac (Jenny's): `scripts/release-mac.sh Calendar` signs
  a build with the family Developer ID, has Apple notarize it, and publishes
  it to family.mason.io/install/calendar (`app-builds/calendar-mac/latest.json`);
  that page's Mac download is dragged into Applications. Installed copies check
  for a newer build at launch, hourly and each time the applet opens, and show
  an **Update** button beside Open Calendar (and in the gear menu): MasonKit's
  `MacUpdate` swaps it in and reopens, as Tuttles does.
- `scripts/install-calendar-mac.sh` builds it here and puts it in Applications
  (signed for this Mac only; a published build is offered over it as an update).
  CI builds it (`.github/workflows/ios.yml`); its rules are tested with the
  phone's (`Calendar/Tests/QuickEntryTests.swift`).
- For trying it out: `--demo` runs on the made-up family week with no sign-in
  (`--me andrew` for whose Mac), `--view <week|day>`, `--applet` opens the
  applet (`--type <words>` with the line typed, `--month` with the month
  open), `--no-window`, `--open <title>` opens an event's card, `--new` a new
  one, `--settings`, `--dark`. In a debug build, `--now 14:45` sets the time
  of day, and `--snapshot <file.png>` writes a picture of the app's own
  windows and quits (it worked with the screen locked until macOS 27.2, where a
  locked screen gives back a blank picture; with someone at the Mac
  it opens over their work and takes their keyboard, so not then), after playing
  `--events "click 510,362; type Dentist tomorrow 3pm; key return"` if given:
  clicks, double-clicks, drags, typing and keys, fed to the window from inside
  the app (`Snapshot.swift`). `--backdrop` puts a busy picture behind, to see
  the glass against. `--render-list <file.png>` draws just the applet's list
  into a picture and quits, opening nothing (so it's fine with someone at the
  Mac): `--now`, `--day 1` for tomorrow, `--plain` for the plain list,
  `--earlier` with what's been unfolded.

## Journal (Mac)

The journal at a desk (scheme `JournalMac`, `Journal/Mac`). It has the name of
Apple's Journal, which lives in `/System/Applications`; ours has a brown
notebook for an icon. Andrew asked for it to feel like Tumblr: the kinds of post side by side across the top of the feed,
with a question as one of them and none of them the default.

- **One window.** Journal and Family are the two feeds (⌘1, ⌘2). Text (⌘N) and
  Photo open a page to write on that looks like the post will; Quote, Link,
  Recap and Question are a sheet over the feed. Dropping photos on the window
  starts a photo post, and pasting on the feed starts whichever kind the
  clipboard holds, filled in: photos, a link, a quote (words in quotation
  marks, with who said it after a dash) or text (`Shared/Pasted.swift`). Recap
  asks which: the recurring questions with "recap" in their name, or a
  chatbot's. Other recurring questions sit beside Question.
- **Everything goes through the website**: `/journal/api/app/<action>`
  (`src/lib/journal/app-posts.ts`), with the app's sign-in as a bearer token
  (`src/lib/supabase/caller.ts`), plus the web journal's own streaming routes
  for the interviewer. The rules for who sees what stay on the server.
  `npm run verify:journal-app -- http://localhost:<port>` tries all of it
  against a local server; add `--fixtures` when an answer's shape changes, which
  refreshes what the app's tests decode.
- **Writing saves itself** (`Shared/Writing.swift`): a post is made on the
  website at the first word, saved at each pause and on quitting, and deleted
  again if it's left empty.
- `Journal/Shared` is meant for the iPhone app too: no window code in it.
- `scripts/install-journal-mac.sh` builds it and puts it in Applications, signed
  for this Mac only. It isn't published for other Macs yet.
- Tests (`Journal/Tests`) have no host app, so running them never opens a
  window. CI builds the app without running them.
- `--demo` runs on a made-up journal with no sign-in; `--website=<url>` uses
  another server. In a debug build `--demo --render=<folder>` writes a picture
  of every page and quits without opening a window (`Mac/DebugRender.swift`).

## Reader

The website's Reader as an iPhone and iPad app (bundle id `io.mason.reader`),
for the owner and parents as on the website. Native: the shelf, offline
copies, the read-aloud player and the Share menu. The reading screen and the
rarely used pages (add a book, Discover, settings) are the website in a web
view; it says it's the app in its user agent (`MasonReaderApp`).

- The web views sign in through the website's `/auth/native-handoff`: the app
  posts its access token and gets a website session of the web views' own.
- The reading screen is one web view for the life of the app, so the
  read-aloud keeps going on the shelf. The website's way back to its shelf goes
  to the native one.
- Offline: an invisible web view loads `/reader/keep-offline` with the books
  being read and the five most recent, which keeps them the way opening them
  would (the website's own offline store), and reports which are on the device.
- Listening: the website's audiobook player plays through the app's
  (`AudioPlayer`, over the `readerAudio` bridge): background audio, Lock
  Screen and AirPods, chapters kept on disk. In the background it moves on to
  the next chapter itself and tells the website when the app comes back.
- Share menu (`ReaderShare`): a web page becomes an article through the
  Chrome extension's extractor (`Share/GetArticle.js`, built by `npm run build`
  in `extension/`) and the website's article ingest; an EPUB goes into the
  Queue and is converted by the website, which then takes the book's own title.

- On an iPhone Duo opened out, the shelf is the iPad grid (it goes by size
  class), and the reading screen is the website's reader at that width.

## Adding an app

A new folder beside `Practice/` and a target in `project.yml` that depends on
MasonKit, with:

- bundle id `io.mason.<app>` and that as its URL scheme, for the sign-in
  redirect;
- `keychain-access-groups: [$(AppIdentifierPrefix)io.mason.shared]`, so it
  opens signed in;
- its folder and scheme in CI's list of apps
  (`.github/scripts/ios-affected.py`).

Then add its redirect URL in Supabase and its record in App Store Connect
(below).

## One-time setup per app

- `io.mason.<app>://auth-callback` in Supabase › Authentication › URL
  Configuration › Redirect URLs (Google sign-in returns there).
- The app's record in App Store Connect (bundle id `io.mason.<app>`) before its
  first TestFlight upload.

## iPhone Duo

Andrew's phone is an iPhone Duo: a 5.4" outer display and a 7.6" inner one
that unfolds. The apps are built with Xcode 27.1 or later, the first SDK that
lays them out across the whole of either display. What keeps them right there:

- Lay out by size class, never by orientation, idiom or `UIScreen.main`. The
  outer display is compact wide; the inner one is regular both ways.
- The apps are portrait only, which the outer display honors. The inner one
  turns with the phone regardless, so every screen has to work in landscape
  there, and in Split View beside another app.
- The status bar, Dynamic Island and camera run down the side, so safe area
  insets are often leading or trailing, and not the same on both sides. Full-
  bleed views that pad themselves (Tuttles' side menu, the house's aspect)
  count all four edges.
- The camera turns its preview and pictures with `RotationCoordinator`
  (Tuttles' `CameraView`), not by assuming portrait.

## Build & test

```sh
cd ios
xcodegen generate                      # project is generated, not committed
xcodebuild -project MasonApps.xcodeproj -scheme Practice \
  -destination 'platform=iOS Simulator,name=iPhone Duo' -derivedDataPath build/dd test
```

CI runs the same, with Xcode 27.1 on the iPhone Duo simulator, for each app
a change touches, and for every app when the change is to something they share, like `project.yml` or MasonKit
(`.github/workflows/ios.yml`). Jobs GitHub cancels for want of a Mac runner
are run again (`ios-retry.yml`).

## Install

- `scripts/install-on-phone.sh [App]`: builds, signs (team S4AV4J8F99,
  automatic) and installs on Andrew's iPhone over the cable or Wi-Fi: the one
  iPhone paired with the Mac, or `PHONE=<id>`. Needs Xcode 27.1 or later.
- `scripts/release.sh [App]`: uploads a build to TestFlight.
- `scripts/release-mac.sh [Tuttles|Calendar]`: publishes a Mac app to
  family.mason.io/install/<app> (see Tuttles (Mac) and Calendar (Mac)).
- `scripts/install-calendar-mac.sh`: builds Calendar for the Mac and puts it in
  Applications (see Calendar (Mac)).
