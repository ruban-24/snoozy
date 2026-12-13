# Uninstalling by hand

The supported way to uninstall is **Settings → About → Uninstall Snoozy…**.
It needs no admin password and handles everything below in the right order.

Use this document if the app will not open, or if the in-app uninstaller
reports a step it could not finish. Steps 1 to 4 use the app. If it will not
open, skip them; step 5 does their work from Terminal.

Some files stay behind after either way of uninstalling. See
[What uninstall leaves behind](#what-uninstall-leaves-behind).

If you are removing Let It Brew rather than Snoozy, use its own
**Settings → About → Uninstall Let It Brew…** instead. Let It Brew's names
differ from Snoozy's throughout.

## Order matters

The closed-lid service must be unregistered **while the app that owns it is
still present**. Deleting the app first strands a registered service with
no owner, and your Mac may keep a modified sleep setting.

1. In **Settings → Agents**, turn off each watched-agent switch. Do this for
   Claude Code, Codex, OpenCode, GitHub Copilot CLI, Pi, Grok Build, Antigravity,
   Qwen Code, and Kimi Code when watched. Turning off Grok Build removes its
   entries from `~/.cursor/hooks.json` and deletes `~/.grok/hooks/snoozy.json`. Snoozy removes any Gemini CLI hooks
   an earlier version added the next time it opens; to remove them by hand,
   delete the entries ending in `__snoozy_gemini_hook` from
   `~/.gemini/settings.json`.
   Turning a switch off removes only the entries, plugin, or extension that
   Snoozy owns. It preserves all other agent configuration.
2. In **Settings → General**, turn off Launch at Login.
3. In **Settings → Closed Lid**, turn off **Keep agents working when the lid is
   closed**.
4. Quit Snoozy.
5. If you skipped steps 1 to 4 because the app will not open, disconnect every
   agent from Terminal. This removes only the entries, plugins, and extensions
   that Snoozy owns:

   ```sh
   '/Applications/Snoozy.app/Contents/Helpers/snoozy' uninstall
   ```

   While Snoozy is not running, it keeps nothing awake, so closed-lid support
   needs no step. Launch at Login is handled in step 10.
6. Unregister the closed-lid service, and wait for it to confirm:

   ```sh
   '/Applications/Snoozy.app/Contents/MacOS/Snoozy' --unregister-daemon
   ```

7. Move `/Applications/Snoozy.app` to the Trash.
8. Delete Snoozy's settings:

   ```sh
   defaults delete com.ruban24.snoozy
   ```

9. Optionally remove `~/Library/Application Support/Snoozy/`.
10. If you skipped step 2, open **System Settings → General → Login Items &
    Extensions** and remove Snoozy from the list if it is still there.
11. If you set an access token for your own ntfy server, delete the
    "Snoozy ntfy access token" item in Keychain Access. The in-app
    uninstaller deletes it for you.

## Do not force the sleep setting

**Do not run `sudo pmset -a disablesleep 0`.**

Snoozy puts back only what it changed: if `SleepDisabled` was `0` before its
hold, it restores `0`, and if it was already `1`, Snoozy leaves it alone. Forcing
`0` assumes your Mac started with sleep enabled, which may not be true — another
tool or your own configuration may have set it deliberately.

To check the current value:

```sh
pmset -g | grep SleepDisabled
```

If that value is not what you expect after uninstalling, please
[open an issue](https://github.com/ruban-24/snoozy/issues/new/choose) with the reading
rather than overwriting it. A wrong baseline is a bug worth fixing.

The same applies to Low Power Mode. While agents work with the lid closed, the
closed-lid service may switch each power source to Low Power Mode, and it
restores the exact recorded energy mode for each source when the work stops,
and again before the service is unregistered. Do not force a value with
`pmset`. If a source was not restored, choose its energy mode again in
**System Settings → Battery**. To check it:

```sh
pmset -g custom | grep -E 'Power:|powermode'
```

## Verifying the removal

```sh
sudo launchctl print system/com.ruban24.snoozy.daemon
```

Should report no such service.

```sh
defaults read com.ruban24.snoozy
```

Should report that the domain does not exist.

## What uninstall leaves behind

Neither the in-app uninstaller nor the steps above remove these. Remove them by
hand if you want them gone.

- **The `snoozy` command.** If you installed it from **Settings → General**,
  remove the link:

  ```sh
  sudo rm /usr/local/bin/snoozy
  ```

  A Homebrew install removes its own link with `brew uninstall --cask snoozy`.
- **Update downloads.** A failed update keeps its download, staged app, and log
  in `~/Library/Caches/com.ruban24.snoozy` until you dismiss its report:

  ```sh
  rm -rf ~/Library/Caches/com.ruban24.snoozy
  ```

- **Copies from an update that could not finish.** If an update could not
  finish replacing the app, it keeps the previous or the new app in a hidden
  folder in Applications so you can recover it. To list them:

  ```sh
  ls -d /Applications/.snoozy-upgrade.*
  ```

  Once Snoozy is uninstalled, remove them with
  `rm -rf /Applications/.snoozy-upgrade.*`.
- **`/Library/Application Support/Snoozy/`.** It holds the closed-lid service's
  recovery state for the sleep setting and the energy mode, and is harmless.
  Remove it only after confirming the service is unregistered.
