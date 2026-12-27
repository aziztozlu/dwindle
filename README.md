# Dwindle

A tiny Mac menu bar app that shows how much of your Claude Code, Codex, Antigravity and Grok limits you have left.

I use several of these and wanted to see what was left without opening each one. So I vibe coded this. It does what I needed, and it is here in case you need it too. It is my first open source project.

![The pill in the menu bar](docs/pill.png)

![The panel with three agents, their 5-hour and weekly limits](docs/panel.png)

## What it does

- A small pill sits in the menu bar with one ring per agent. The fuller the ring, the more you have left.
- Hover to see the numbers. Click to open the panel: the outer ring is the 5-hour limit, the inner ring is the weekly one.
- At 20% left the ring turns yellow. At 10% it turns red and the number stays visible. If the weekly limit is in the red, the pill shows it instead of the 5-hour one.
- `?` means the measurement is more than 15 minutes old. `–` means there is no valid measurement.
- An agent with only a weekly (or monthly) limit, like Grok, has a single ring.
- Right-click for the last measurement time, settings, start at login and quit.

The button at the top left of the panel turns it into the settings:

- **Tools:** click a ring to hide or show that agent. Hidden agents are not measured.
- **Appearance:** follow the system, light or dark. It starts dark.
- **Measure:** automatic, every 30 seconds, every minute, only after use and when you look, or your own interval from 30 seconds to 10 minutes.
- **Warn at:** how much is left when the ring turns yellow and red, in steps of 5%. Either one can be turned off.

![Settings in the panel: tools, appearance, how often to measure and when to warn](docs/settings.png)

![The panel in the light appearance](docs/panel-light.png)

Only the agents installed on your Mac are shown. For Antigravity it shows the limit of the Gemini models. The app speaks English, and Turkish when your Mac does.

## Install

You need macOS 14 or later and at least one of the four agents, signed in.

1. Download the `.dmg` from the [latest release](https://github.com/aziztozlu/dwindle/releases/latest).
2. Open it and drag Dwindle to Applications.
3. Open Dwindle from Applications. The rings appear in the menu bar; there is no Dock icon.

The app is signed and notarized by Apple. The same download works on Apple Silicon and Intel, but I have not tried it on a real Intel Mac. It does not update itself: to update, quit Dwindle and replace it with the new version.

### Build it yourself

You also need Xcode 16 or later:

```bash
./build.sh
open "Dwindle.app"
```

`build.sh` builds the app into this folder. Move it to Applications if you like.

### Remove it

Right-click the pill, turn off Start at login, quit, and delete the app. This clears the saved measurement:

```bash
defaults delete io.github.aziztozlu.dwindle
```

If you added your own icons, also delete `~/Library/Application Support/Dwindle`.

## How it reads the limits

It runs the agents' own commands. It sends no prompt to a model, and it does not read or store your sign-in details.

| Agent | Command |
|---|---|
| Claude Code | `claude -p /usage` |
| Codex | `codex app-server`, method `account/rateLimits/read` |
| Antigravity | `agy usage --json` |
| Grok | `grok usage --json`, only from `~/.grok/bin` |

Grok needs [its command-line tool](https://docs.grok.com/build/whats-new), version 2 or later, signed in with `grok login`; the Grok Build app alone is not enough.

- When you use an agent on this Mac, its conversation files change, and the app measures that agent within seconds. It only looks at which files changed, not at what is in them.
- Use from your phone or another computer shows up through a regular measurement: every 2 minutes, or every 5 minutes for an agent you have not used for half an hour. Pointing at the pill also measures. It stops while the display is off and slows down when an agent keeps returning errors.
- It turns off the agents' self-update for these runs, so measuring a limit never changes another app.
- To find the commands, it asks your login shell for its `PATH` once at start.

- It makes no network connection of its own; the agents' commands talk to their own services. It stores only the last measurement, on your Mac.

The companies behind the agents have not reviewed or approved this app, and the regular measurements run on your own account. You can change how often they run, or turn them off, in the settings. Antigravity is measured at most once a minute.

**Antigravity:** Google's terms allow running its command-line tool without its interface, but they do not mention regular measurements like these. A reply on [Google's developer forum](https://discuss.ai.google.dev/t/policy-clarification-using-agy-p-usage-output-format-json-for-a-personal-local-dashboard-google-ai-pro/203369) says automated polling with `agy -p` is not supported on personal plans. Dwindle runs `agy usage --json` instead, but also on a timer. Google can suspend Antigravity access for breaking its [terms](https://antigravity.google/terms), so decide for yourself whether to use Dwindle with it. You can hide it, or set Measure to "On look" so nothing runs on a timer.

These commands belong to the agents and can change. If one does, that agent shows `–` or an old measurement until the app is fixed.

## Icons

Dwindle does not ship any company logos, only its own icon. It reads each logo from the agent's app installed on your Mac, and falls back to that app's icon, then to a plain symbol.

If a logo is missing, or you want a different one, paste this to your own agent:

```text
Dwindle is a menu bar app that shows my Claude, Codex, Antigravity and
Grok limits.
Find the logos of the agents I use in the apps installed on this Mac, without
changing those apps. Save each one as a square PNG with a transparent
background, at least 128 pixels wide, that reads well on both black and white. Put them in
~/Library/Application Support/Dwindle/Icons as claude.png, codex.png,
antigravity.png and grok.png. Skip any you cannot find. Do not download anything or write
anywhere else. Then quit and reopen Dwindle.
```

## Development

`swift test` runs the tests. `"Dwindle.app/Contents/MacOS/Dwindle" --log` prints each measurement, and `--render <folder>` draws every state to PNG files with sample values. `./release.sh --dene` builds the download without signing it for distribution. Names and comments in the code are in Turkish.

## Not affiliated

This is an independent project. It is not affiliated with, endorsed by or sponsored by Anthropic, OpenAI, Google or xAI. Claude, Codex, Gemini, Antigravity and Grok are trademarks of their owners, and so are the logos in the screenshots above.

## License

[MIT](LICENSE)
