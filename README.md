<p align="center"><img src="brand/icon.png" width="190" alt=""></p>

# Ichor

What is left of your AI plans, in the menu bar of your Mac.
Each limit is a vial drawn in characters: full when it resets, and lower as you use it.
Click a vial, and a curve shows how it went down and where your pace leads.

<p align="center"><img src="brand/board.png" width="720" alt="The panel in dark, and the page of a limit in light"></p>

<p align="center"><a href="https://ichor.ben-soussan.com/">ichor.ben-soussan.com</a></p>

## What it does

- **Your limits**: session, week, month, by model. The `<` to the right of a vial marks where you would be at a steady pace.
- **One sentence** that says if it will last, and if not, when it runs out.
- **A page for each limit** (click a vial): the curve since the last reset, and where your pace leads.
- **What you spent** with Claude Code and Codex, at API prices, by day, month, model and folder.
- **Widgets** on your desktop: one tool, all of them, or what you spent. Turn them on in the settings, small or large, and drag them where you like.
- **Outages** of Claude, OpenAI, GitHub Copilot and Cursor.
- **Alerts** when little is left, when a limit resets, and when a week ends soon with much of it unused. They can also run a program of yours (`hook`).
- **Several accounts** of Claude and Codex, side by side. Add one in two clicks: your browser opens, you sign in, and it is there.
- **90 tools**: 5 found on their own (Claude, Codex, Copilot, OpenCode Go, Cursor) and 85 to add, most of them with their key.

Green is fine, orange is under 25%, red is under 10%.
You can change the theme in the settings. Potion is the vial in characters, in any colour you like. With Coffee, a cup seen from above empties. With Blood, it is a bag on its hook, and what you use ends up on the floor. With Eye, a tired eye closes as you get to the end, and it looks at your mouse.

## Install it

```sh
curl -fsSL https://ichor.ben-soussan.com/install.sh | sh
```

It needs macOS 15 or later and an Apple chip. The same line with `| sh -s -- uninstall` removes everything but your settings, your keys and your history.
When there is a new version, the panel says so: click **Update**, and Ichor comes back a few seconds later. The same line in the Terminal does it too.

The app is not signed by Apple: macOS would refuse to open it if you downloaded it with a browser. From the Terminal, it opens.

To build it yourself, you need [Blood](https://github.com/anomalyco/blood):

```sh
blood run pack.main               # builds out/Ichor.app
blood run pack.main -- install    # and copies it to /Applications, with the `ichor` command
blood run pack.main -- zip        # and makes the archive that the site downloads
```

## Several accounts

Ichor shows the accounts it finds on this Mac, and only those. To add one: Settings, Add, then Claude or Codex.
Your browser opens to sign in, in a private window when another account of the same tool is here already, since the site would take that one.
If Claude Code or Codex is missing, the Terminal offers to install it first.

Each account after the first has a folder of its own, `~/.claude-work` or `~/.codex-work`, the way [Claude Code suggests](https://code.claude.com/docs/en/authentication).
The ones you had made yourself under such names are found too. Each gets a command of the same name, in `~/.local/bin`:

```sh
claude-work    # Claude Code, with that account
```

## In the terminal

```sh
ichor status [--json]    # what is left
ichor costs [--json]     # what you spent
ichor tools              # the tools you can add, and what each needs
ichor key zai            # keeps a key, read from the standard input
```

## Your data

- The sessions of your tools are read, never changed. Each goes only to its own service. When the one of Claude Code has run out, Ichor opens Claude Code for a moment so that it renews it. That takes nothing from your plan.
- The keys you type are in `~/.config/ichor/keys`, which only you can read. They are not encrypted.
- Each tool you add is asked in a process of its own, at its own address. A redirect to another site is not followed.
- Once a day, it asks GitHub for the number of the latest version. You can turn that off in the settings.
- Nothing else is sent: there is no account, and there are no analytics.

## Work on it

```sh
blood pkg fetch                # what it needs, the first time
blood check && blood test      # the code and its tests
blood run shots.main           # a picture of each page in out/shots
```

GitHub checks, tests and builds each pull request. Each merge into `main` is then released under the next number, 0.6.1 after 0.6.0, and the panel offers the update. Only the README or the site changed? Then nothing is released.
For a larger step, choose the number in your pull request: `sh .github/version.sh 0.7.0`.

| Folder | |
|---|---|
| `app/` | the app, in Blood |
| `mac/` | what only macOS can do, in Objective-C |
| `tools/` | builds `Ichor.app` |
| `shots/` | takes the pictures of the pages |
| `fonts/` | OpenMono, and Familjen Grotesk for the other themes, with what makes them lighter |
| `brand/` | the logo |
| `docs/` | the site, and `install.sh` |

To add a tool, write a line in `app/tools.blood`, a function in one of the `app/ask_*.blood` files, and a made-up answer in `app/samples.txt` for the tests.

## Thanks

Model prices come from [models.dev](https://models.dev). The typeface is [OpenMono](https://openmono.com) by Anomaly (OFL license, in `fonts/OFL.txt`), and [Familjen Grotesk](https://github.com/Familjen-Sthlm/Familjen-Grotesk) in the other themes (OFL license, in `fonts/OFL-Familjen.txt`).
