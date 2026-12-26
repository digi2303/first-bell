# First Bell

[Türkçe](README.tr.md)

I get a lot of school mail, and most of it doesn't matter. First Bell is a small Mac app that finds the part that does: homework, deadlines and messages from real people. It reads your inbox in Apple Mail and gives you a short list in the menu bar.

It's free, and your mail never leaves your Mac.

**[Download it from the website](https://digi2303.github.io/first-bell/)**

<img src="site/images/popover-en.png" width="380" alt="First Bell showing two deadlines and two important mails. The people are made up.">

## What it does

- Gives you a short brief in the morning, after school and in the evening, and a look back at the week on Sunday.
- Finds deadlines in English and Turkish mail. You can send them to Reminders or Calendar.
- Lets you check off mails and deadlines you've dealt with, so the list stays short.
- Lets you add your own deadlines, for homework that was only mentioned in class.
- Leaves out newsletters, promotions and "assignment submitted" mail. You can always see what it skipped and why.
- Lets you search your old briefs.
- Has a Student Mode and a Teacher Mode.
- Has a widget with your next deadline.

It only reads. It can't send, move or delete your mail, or mark it as read.

## What you need

- macOS 14 or later, on Apple silicon or Intel
- Your school account in Apple Mail

If your Mac has Apple Intelligence, First Bell uses it to write a short sentence about each mail. If not, you see the first useful sentence from the mail itself.

So far I've only tested it on macOS 27 with Apple silicon. It should work on older versions and on Intel, but nobody has confirmed that yet. If you try it, please [tell me how it went](https://github.com/digi2303/first-bell/issues).

## Installing it

1. Open the file you downloaded and drag First Bell onto Applications.
2. Open First Bell. Your Mac will say it can't check the app. Close that message.
3. Go to System Settings > Privacy & Security, scroll down and click Open Anyway. The button only stays for about an hour.
4. Type your Mac password. You only do this once.

On macOS 14 you can also hold Control, click the app in Applications, choose Open, then click Open again.

You see the warning because Apple only checks apps from developers who pay a yearly fee, and I don't. All the code is here, so you can check it yourself.

## Good to know

- Summaries can be wrong. Open the mail when it matters.
- First Bell can only prepare your briefs while it's running.
- Some schools don't let you use your account in Apple Mail. First Bell can't change that, but your school's IT staff might.
- First Bell has nothing to do with any school, Google or Apple.

What it reads and saves is described in [PRIVACY.md](PRIVACY.md). What might come next is in [ROADMAP.md](ROADMAP.md).

## Building it yourself

You need Xcode 26 or later. Open `FirstBell.xcodeproj` and run the `FirstBell` scheme. To see every screen with made-up mail and without giving any permission, start the app with `--demo`.

The project file comes from `project.yml`. If you add or remove files, run `xcodegen generate` ([XcodeGen](https://github.com/yonaskolb/XcodeGen)).

Most of the logic is in the Swift package `BellKit`, which has its own tests:

```bash
swift test --package-path BellKit
```

| Folder | What's in it |
|---|---|
| `App` | The menu bar, windows, setup, settings and help |
| `Widget` | The widget |
| `BellKit` | Mail rules, deadlines, summaries, schedule and database |
| `site` | The website |
| `scripts` | Release tools, explained in [RELEASING.md](RELEASING.md) |
| `spikes` | Early experiments and what came out of them |

## License

[MIT](LICENSE). First Bell uses [GRDB](https://github.com/groue/GRDB.swift) and [Sparkle](https://sparkle-project.org).
