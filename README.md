# First Bell

A free Mac app for students and teachers. It reads your recent mail in Apple Mail and shows only what matters, one sentence each, with the deadline.

[Website and download](https://digi2303.github.io/first-bell/) | [Privacy](PRIVACY.md) | [Roadmap](ROADMAP.md)

## What it does

- Sits in the menu bar and prepares a morning, an after school and an evening brief, plus a weekly recap on Sunday.
- Finds deadlines in English and Turkish mail. You can add them to Reminders or Calendar with a click.
- Lets you add your own deadlines, for homework that was only mentioned in class.
- Keeps your briefs and searches them by sender, subject or summary.
- Skips receipts such as "assignment submitted", newsletters and promotions. The Skipped list shows every mail it left out and why.
- Has a Student and a Teacher Mode, and knows which school domain belongs to teachers if you tell it.
- Has a small and a medium widget with your next deadline.
- Never sends, moves, deletes or marks mail. It only reads.

Everything happens on your Mac. There is no account and no server.

## What you need

- macOS 14 or later, on Apple silicon or Intel
- Your mail account set up in Apple Mail
- Optional: a Mac with Apple Intelligence. It writes the summaries. Without it, First Bell shows the first useful sentence of the mail.

First Bell was developed and tested on macOS 27 with Apple silicon. It is built for macOS 14 and Intel too, but nobody has confirmed it there yet. Reports are welcome.

## Install

1. Download the DMG from the [website](https://digi2303.github.io/first-bell/), open it and drag First Bell to Applications.
2. Open First Bell. macOS says it cannot check the app. Close the warning.
3. Open System Settings, Privacy & Security, scroll down and click Open Anyway. The button stays for about an hour.
4. Enter your Mac password. You only do this once.

On macOS 14 you can Control-click the app in Applications instead, choose Open, and click Open again.

The warning appears because First Bell is not registered with Apple, which costs a yearly fee. The app is not checked by Apple. The full source code is here, so anyone can look at what it does.

## Build it yourself

You need Xcode 26 or later. It was made with Xcode 27.3. Open `FirstBell.xcodeproj` and run the `FirstBell` scheme. The project file is made with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `project.yml`, so run `xcodegen generate` after you add or remove files.

Start the app with `--demo` to see every screen with invented mail and without any permission.

The logic is in the Swift package `BellKit`:

```bash
swift test --package-path BellKit
```

| Folder | Content |
|---|---|
| `App` | Menu bar, windows, setup, settings and help |
| `Widget` | The widget |
| `BellKit` | Mail rules, deadlines, summaries, schedule and database |
| `site` | The website |
| `scripts` | Release tools, described in `RELEASING.md` |
| `spikes` | Early experiments and what they showed |

## Good to know

- Summaries are written by a small model on your Mac and can be wrong. Open the mail when it matters.
- Briefs are only prepared while First Bell is open.
- First Bell is not connected to any school, to Google or to Apple.

## License

MIT, see [LICENSE](LICENSE). First Bell uses [GRDB](https://github.com/groue/GRDB.swift) and [Sparkle](https://sparkle-project.org).
