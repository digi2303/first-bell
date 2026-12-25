# First Bell plan

## Phases

Each phase ends with a building app, passing tests and a short report. Work stops there until digi answers.

### Phase 0: test the risks

Small experiments in `spikes/`, results in `spikes/RESULTS.md`.

1. Read the 20 newest inbox messages from Apple Mail, time it, confirm nothing is marked as read
2. Read and write the Shortcuts folder in iCloud Drive, note every prompt
3. Summarize three English and three Turkish mails with Foundation Models
4. Generate, sign and import a tiny Shortcut that saves a file
5. Two builds with the self-signed certificate, check that the Mail permission survives
6. Universal app for macOS 14 with weakly linked Foundation Models
7. Widget without a Team ID

### Phase 1: mail

- Xcode project, `BellCore`, `BellMail`, `BellSummary`, fake providers and demo mode
- Database and migrations
- Apple Mail provider: accounts, newest first, time limits, duplicates by Message-ID
- Importance rules with a pattern data file and fixtures in English and Turkish
- Deadline finder in both languages
- Foundation Models engine and plain engine
- Skipped list, basic popover
- Event dates, such as a trip or a party, shown in the words of the mail and kept apart from deadlines (added by digi on 25 December 2026)

Needs from digi: redacted samples of real Google Classroom and school mail.

### Phase 2: briefs and actions

- Scheduler: three briefs, missed brief after sleep, refresh about every 30 minutes
- Notification grouping
- Reminders and Calendar actions
- Main window and history

### Phase 3: moved to version 2

On 25 December 2026 digi moved health out of version 1. The iPhone Shortcut and its two files go with it, because they exist to bring health data to the Mac. See `ROADMAP.md`. Phase 4 comes next.

### Phase 4: setup and polish

- Weekly recap with deadlines and mail, without health
- Setup window, Help window, "Check my setup", Settings, all without health or iPhone steps
- Turkish, accessibility
- App icon (done early, on 25 December 2026)
- Widget, only if Phase 0 approves it. Built and working on the desktop

Built on 25 December 2026, waiting for the design review. Checks are in `spikes/RESULTS.md`, section 10.

### Phase 5: release

- Signing, DMG, Sparkle feed, a real update test
- Website, `README.md`, `PRIVACY.md`, `RELEASING.md`, `ROADMAP.md`, MIT license
- Test on a clean macOS user account

Built on 25 December 2026. Nothing is published. Checks are in `spikes/RESULTS.md`, section 11. The clean account is still to do.

### After 1.0: modes

- Student and Teacher Mode. Teachers cannot mark someone as their teacher
- Each school domain can be for everyone, for teachers or for students. No school is named in the app
- The parent of a school address is suggested too, so a student at `my.lakeside.example` is asked about `lakeside.example`
- The own address suggests a mode. The person decides

### After 1.0: search and own deadlines

- Search in History looks through senders, subjects and summaries. Full mails are not saved, so they cannot be searched
- Own deadlines have a title, a day and an optional time. They appear in the briefs, alerts and the widget, but never count as mail
- Own deadlines stay until their date is older than the history setting. Missed ones are listed under Past
- No alert comes in the first two hours after adding one

## Open risks

| Risk | Why it matters | How it gets settled |
|---|---|---|
| Mail is slow right after it starts | Bodies can time out during the first brief | Phase 1: details first, bodies later, retries |
| Read status on the mail server | Checked only in Mail on the Mac so far | Phase 1: compare with webmail |
| Turkish quality of the on-device model | Half of the audience | Phase 1: larger test set, sentences checked in code |
| Widget without a Team ID | Moves to version 2 if it asks again after a restart or update | Works on the desktop. An update went fine. Look again after a restart |
| Sparkle and Open Anyway with a self-signed app | Updates could lose permissions or ask again | One real update kept everything and did not ask. The first Open Anyway of a downloaded copy is still to be seen |
| Only one macOS version and one Apple silicon Mac at hand | macOS 14 and Intel behavior can be built and partly run, but not proven | Rosetta, a macOS 14 virtual machine or a borrowed Mac before release |
| Classroom mail wording is not documented | Receipt rules need real samples | Start of Phase 1 |
