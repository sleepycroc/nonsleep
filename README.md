# NonSleep

NonSleep is a free macOS menu bar app that keeps your Mac awake. You can turn it on by hand for a set time, or let rules turn it on when an app is running, when a process is still working, or during scheduled hours. It can also keep the Mac running with the lid closed.

Git conventions: [docs/contributing/git](docs/contributing/git/)

## Requirements

- macOS 13 or later
- Xcode 26 or later (CI builds with Xcode 26.6)

## Install from source

There's no notarized download yet, so you build the app yourself:

```sh
git clone https://github.com/sleepycroc/nonsleep.git
cd nonsleep
scripts/build-app.sh
open build/NonSleep.app
```

The bundle is ad-hoc signed, not signed with a Developer ID. A copy you build on your own Mac normally opens without a warning. If you copy it to another Mac and Gatekeeper blocks it, try to open it once, then allow it under System Settings > Privacy & Security > Open Anyway. (On macOS 14 and earlier, Control-click > Open in Finder also works.)

NonSleep asks for notification permission so it can tell you when a watched process finishes. If you don't see those notifications, allow NonSleep under System Settings > Notifications.

## Build and test

```sh
swift build
swift test
```

## App bundle

```sh
scripts/build-app.sh
```

This writes an ad-hoc signed `build/NonSleep.app`.

## Using NonSleep

NonSleep lives in the menu bar. You can show its controls either as a popover panel or as a classic dropdown menu, and switch between the two from the menu. Rules and safety options are edited in the Settings window, opened from the menu.

### What it can keep awake

Each session or rule picks one or more targets:

| Target | Effect |
|---|---|
| Display | Keeps the screen on, so the idle lock screen doesn't appear. |
| System | Keeps the Mac running while the display is allowed to turn off. |
| Lid closed | Keeps the Mac running with the lid closed. Needs the one-time admin setup described in [Permissions](#permissions). |
| Disk | Keeps disks from idling to sleep. |

### Manual sessions

Turn NonSleep on by hand with these options:

- a preset: 30 minutes, 1 hour, 2 hours, or 4 hours;
- a custom length from 1 to 1440 minutes;
- until a clock time (if that time has already passed today, it means tomorrow);
- no end time, until you turn it off.

The custom length and the clock time are typed in the popover panel; the classic menu offers the presets and "until you turn it off".

### Rules

A rule pairs one condition with a set of targets. It's active while its condition holds:

| Condition | Active while |
|---|---|
| App running | a chosen app (matched by bundle ID) is running. |
| Process running | a specific running process is alive. NonSleep tracks that exact process, even if a new process later reuses its PID. When it exits, NonSleep deletes the rule and sends one notification. If it ended while NonSleep wasn't running, the rule is removed at the next launch without a notification. |
| Weekly schedule | the current time falls inside the weekly hours you set. |

Together with manual sessions, that's four ways to turn it on. You can disable a rule without deleting it.

### How rules combine

- Targets add up. If one rule asks for Display and another for System, you get both.
- A manual session's targets are added on top of the active rules' targets.
- Turning NonSleep off by hand wins. It ends the manual session and pauses automatic rules. The pause lasts until the set of active rules changes, for example when another app starts, a process exits, or a schedule window opens or closes. After that, rules apply again.

## Safety and restore

Lid-closed mode is the one target that can do harm, since a Mac in a bag with the lid closed can overheat or drain its battery. NonSleep releases lid mode when:

- the Mac is on battery at or below the battery floor (20% by default, adjustable), or
- the thermal state reaches serious or critical.

Only lid mode is released. Display, System, and Disk stay on even on low battery, so a Mac kept awake that way still drains its battery.

Lid mode works by running `pmset -a disablesleep 1`. That setting stays in place until something turns it back off, so NonSleep resets it with `pmset -a disablesleep 0` through three safeguards:

1. **Journal at launch.** NonSleep records that lid mode is on. If the app quits unexpectedly, the next launch sees the record and resets lid sleep.
2. **Watchdog.** A small helper process watches the app and resets lid sleep if the app crashes.
3. **Login agent.** A LaunchAgent at `~/Library/LaunchAgents/com.sleepycroc.nonsleep.lid-restore.plist` resets lid sleep at your next login, which covers reboots and power loss. The plist is only written, never loaded while lid mode is on, because loading it would end lid mode right away.

## Permissions

Display, System, and Disk need no special permissions.

The first time you turn on lid-closed mode, macOS asks for an administrator password once. NonSleep uses it to install the file `/etc/sudoers.d/nonsleep`, which lets your user run exactly two commands without a password, and nothing else:

```
# Installed by NonSleep: allows only toggling lid-closed sleep.
<your-user> ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1
```

It also writes the login agent plist described above.

### Removing them

```sh
sudo rm /etc/sudoers.d/nonsleep
rm ~/Library/LaunchAgents/com.sleepycroc.nonsleep.lid-restore.plist
```

Settings and lid-restore state live in `~/Library/Application Support/NonSleep/`. Delete that folder to reset NonSleep completely.

If lid sleep ever stays off (for example, `pmset -g` shows `SleepDisabled 1` while NonSleep isn't running), reset it by hand:

```sh
sudo pmset -a disablesleep 0
```

## Known limitations

- macOS still sleeps when the battery is critically low. NonSleep can't stop that and doesn't try to.
- Closing the lid still locks the screen, even in lid-closed mode. The Mac keeps running, but you'll unlock it when you open the lid.
- If the display is allowed to sleep (System without Display), the screen locks according to your settings in System Settings > Lock Screen.

## Configuration

Settings and rules are stored in:

```
~/Library/Application Support/NonSleep/config.json
```

The app manages this file. To point it at another file (useful for testing), set the `NONSLEEP_CONFIG_PATH` environment variable.

## Roadmap

v2 plans to add an MCP server and a command-line interface, so scripts and agents can start sessions and manage rules.
