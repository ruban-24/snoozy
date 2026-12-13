# Support

Snoozy is maintained on a best-effort basis, without a response-time or
compatibility commitment.

## Before opening an issue

Confirm that:

- you are running the newest published release;
- the affected session is local, not remote, cloud-hosted, or over SSH;
- you checked the agent's connection state in **Settings → Agents**;
- Snoozy is not paused and no battery or thermal safety gate is active; and
- you restarted a session that was already open when its hooks changed.

## Troubleshooting

**A Working session is not showing up.** Check the agent's connection state in
**Settings → Agents**. Confirm the session is local and restart it if it was
already open when the hooks changed.

**An agent says Action needed or Couldn't connect.** In **Settings → Agents**,
follow the message shown under that agent, then choose **Refresh Connections**.
If the message reports an invalid configuration, review the agent's user-scoped
path in [Privacy and local data](docs/PRIVACY.md) and fix only the reported
issue.

**Codex asks me to run `/hooks`.** Codex requires explicit trust for the hooks
Snoozy installs. Run `/hooks` inside Codex, trust the Snoozy entries,
then return to **Settings → Agents**. The connection refreshes automatically;
choose **Refresh Connections** if it does not.

**My Mac sleeps while an agent appears to be running.** Confirm the session is
listed as **Working**. Snoozy lets the Mac sleep when a session becomes Idle,
the app is paused, or a battery, thermal, or power-status safety gate requires
the Mac to sleep.

**A session stays Working after the agent stops.** Point at the session in the
menu and choose **Stop tracking** to release it immediately. Snoozy relies on
lifecycle hooks, so a missing terminal event can leave a record Working until
the 12-hour stale record backstop removes it.

**Closed-lid support is unavailable.** Confirm Snoozy is running directly
from the Applications folder, such as `/Applications/Snoozy.app`. Then check
**System Settings → General → Login Items & Extensions → App Background
Activity** for the closed-lid service approval.

**Can Snoozy follow remote, cloud, or SSH sessions?** No. It observes only
supported local sessions running on the same Mac.

## Installation, updates, and removal

**Why must the app be in `/Applications`?** The privileged closed-lid service
works only with the signed Snoozy app directly inside `/Applications`. Running
from a subfolder, mounted DMG, or Downloads disables closed-lid management.

**Do settings survive an update?** Yes. Updating replaces the app bundle while
leaving preferences, agent connections, and session data in place. About 30
seconds after launch, Snoozy checks GitHub for release metadata if it has
not attempted an automatic check in the previous 24 hours. To check now, use
**Settings → General → Check for Updates…**. Downloads always require
confirmation.

**Is Snoozy available through Homebrew or the App Store?** Homebrew, yes:
`brew install --cask ruban-24/tap/snoozy` installs the same signed, notarized
DMG from [GitHub Releases](https://github.com/ruban-24/snoozy/releases/latest).
It is not on the App Store.

**What if the app will not launch when I need to uninstall it?** Follow the
[manual uninstall procedure](docs/UNINSTALL.md). The order matters because the
background service must be unregistered while its owning app is still present.

**I used Let It Brew, Snoozy's earlier name. How do I switch?** Uninstall it
from its Settings → About first, then install Snoozy. Running both is not
supported. Settings, agent connections and phone alert topics don't carry
over, so set them up again.

## Safety and privacy

Ordinary use does not need admin rights. Closed-lid support installs a
privileged background service, the closed-lid service, after you approve it in
System Settings. Declining
that approval leaves ordinary open-lid holding available.

Snoozy has no account, cloud service, or telemetry. It never uploads agent
sessions or project files. Phone alerts, once you set them up, send their text
through ntfy. The text can name the agent, the project folder, or the program
you held, never its arguments.
Automatic and manual update checks contact GitHub for
release metadata and, after confirmation, download the DMG and checksum. See
[Privacy and local data](docs/PRIVACY.md) and the
[architecture document](docs/ARCHITECTURE.md) for details.

If Snoozy crashes while keeping the lid-open Mac awake, macOS releases the
app's power assertion with the process. For closed-lid support, the closed-lid
service
restores the recorded `SleepDisabled` value after a crash or reboot.

## Reporting a problem

Use [GitHub Issues](https://github.com/ruban-24/snoozy/issues) for
reproducible bugs and scoped feature requests. Include:

- the Snoozy version and build;
- the macOS version and Mac model;
- clear reproduction steps; and
- the visible state or error message.

Do not include private project contents, prompts, agent responses, unrelated
agent configuration, credentials, or logs containing any of them.

Report security or power-safety vulnerabilities through the private reporting
link in [SECURITY.md](SECURITY.md), not a public issue.
