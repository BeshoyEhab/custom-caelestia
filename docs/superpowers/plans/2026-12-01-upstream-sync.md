# Upstream Sync `e72df8eb → d88fc0a1` (2026-12-01) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Refresh the vendored upstream tree to `d88fc0a1` and hand-port the eight commits whose behaviour this fork can consume — a utilities width lerp, two nmcli process fixes, the Bluetooth `bonded`→`paired` correction, an active-window title animation guard, localised PAM messages, the idle-inhibit toggle, and the visualiser centre gap — while leaving the multimedia, shader, face-auth, CI and nix commits documented but unported.

**Architecture:** Refresh `shell/upstream` first (excluded from deployment by `install.sh`, so it cannot affect the live shell). Then port each fix into the fork's own file, rewritten against fork conventions (`qsTr` instead of `Tr.tr`, `Config.*` instead of `GlobalConfig.*` where the fork already uses that form, the fork's rewritten Nexus pages and `Internal/` namespace). Only the visualiser task touches C++, so only it needs a plugin rebuild.

**Tech Stack:** Quickshell QML, C++ QML plugin (`shell/plugin/`), `tests/run.sh` (29 suites plus `tests/upstream_ports_test.sh`), `qmllint`.

**Spec:** Derived from `git -C ~/caelestia log e72df8eb..origin/main` on 2026-12-01: **18 non-merge commits, 47 changed files**. Vendored base `e72df8eb`.

## Global Constraints

- Work in the worktree `/home/Bisho/.local/share/opencode/worktree/0ccf01/widget-foundation`, on branch `chore/upstream-sync-2026-12-01`, created from `master` **after Plan B (`widget-surfaces`) is merged** — Plan B rewrites `ContentWindow.qml`, `bar/popouts/Bluetooth.qml` and `bar/components/ActiveWindow.qml`, so the sync must start on top of it.
- Every port uses `qsTr`, never `Tr.tr` — this fork has no I18n module and `Tr` would be a load-time `ReferenceError`.
- No cosmetic-only commits, no CI/nix/README changes, no `./merge-upstream.sh merge-all`.
- `bash tests/run.sh` is green after every task; each port adds assertions to `tests/upstream_ports_test.sh` so deleting the fix fails the suite.
- Only Task 9 writes the live config (`~/.config/quickshell/caelestia`). The plugin rebuild is the user's `sudo ./install.sh --build` because only Task 8 touches C++.
- Commit after every task; cite the upstream SHA in the message. No push until the whole branch is verified.

**Scope table (all 18 commits, oldest first):**

| Commit | Subject | Disposition |
|---|---|---|
| `0e6da612` | fix(services): ignore invalid JSON responses from Hyprland | skip — edits `plugin/.../hyprextras.cpp`, absent in this fork; `services/Hypr.qml` does no JSON parsing |
| `4cb1b36b` | ci: include lib in docker image | skip — CI |
| `2665432b` | ci: set up ccache and ctcache | skip — CI |
| `f6fd2ae2` | feat(lock)!: generic face-auth config + visage | defer — feature: new `assets/pam.d/visage`, `lockconfig.hpp` option, nix package |
| `8c3cb1d5` | chore(nix): flake inputs | skip — nix |
| `284d111f` | fix(services): override LANGUAGE env in procs | **port** — Task 3 |
| `1e44367c` | feat(bar): suppress title anim based on distance | **port** — Task 5 |
| `374d3ce3` | fix(daemons): read idle inhibit flag directly | **port** — Task 7 |
| `a1cceed4` | fix(lock): show PAM messages on non-English locales | **port** — Task 6 |
| `9a60cc0b` | fix(multimedia): visual caching bugs | defer — fork builds no `Caelestia/Multimedia` plugin |
| `fb870e26` | fix(bar,nexus): use paired for bluetooth devices | **port** — Task 4 |
| `6e6577dd` | fix(services): destroy completed nmcli procs | **port** — Task 2 |
| `e2d12b9c` | fix(utilities): prevent lerp to sidebar if already open | **port** — Task 1 |
| `a1a2be81` | fix(shaders): add passthrough vertex shader | defer — fork has no `Caelestia/Shaders` module; wallpaper impl is fork-owned |
| `3605357e` | fix: remove unused imports and update incorrect GameMode reference | skip — cosmetic; the fork's `GameMode.enabled` is already correct |
| `7188d480` | feat(config): add visualiser center gap config option | **port** — Task 8 (C++) |
| `77a7e1e7` | fix(multimedia): keep transparency in cached images | defer — same missing `Multimedia` plugin |
| `d88fc0a1` | chore(nix): update flake inputs | skip — nix |

## Review Focus

1. **The default `centerGap = 0.2` must reproduce the old hardcoded `0.4 / 0.6` split exactly** — otherwise every visualiser jumps on first launch. Pinned by Task 8's arithmetic assertion.
2. **`paired` is the property Quickshell exposes, `bonded` is not** — a wrong name silently shows no "disconnect" button and no saved devices. Pinned by Task 4's `deny bonded` assertion.
3. **`onPamMessage` fires for prompt messages too** — showing "Password:" as a lock error would be a regression. Pinned by Task 6's `!responseRequired` assertion.
4. **The nmcli callback must still run and `processFinished` must still be emitted before `destroy()`** — destroying first would drop callbacks and leave connections half-applied. Pinned by Task 2's ordering assertion.
5. **Idle inhibit must not disable idle monitors when the toggle is off** — Task 7's `&&` ordering assertion.

---

### Task 0: Land Plan B, branch, refresh the vendored base

**Files:**
- Modify: `shell/upstream/` (whole tree)

**Interfaces:**
- Consumes: `master` containing the merged `widget-surfaces` branch; `~/caelestia` at `d88fc0a1`
- Produces: branch `chore/upstream-sync-2026-12-01` on top of merged Plan B; `shell/upstream` byte-identical to `d88fc0a1`

- [x] **Step 1: Confirm Plan B is merged**

```bash
cd /home/Bisho/.local/share/opencode/worktree/0ccf01/widget-foundation
git checkout master
git log --oneline -3          # expect the widget-surfaces merge on top
git status --porcelain | wc -l   # expect 0
```

- [x] **Step 2: Create the sync branch**

```bash
git checkout -b chore/upstream-sync-2026-12-01
```

- [x] **Step 3: Recopy the upstream tree**

```bash
rm -rf shell/upstream && mkdir -p shell/upstream
git -C ~/caelestia archive d88fc0a1 | tar -x -C shell/upstream
```

- [x] **Step 4: Prove the copy is exact**

```bash
rm -rf /tmp/opencode/upnew && mkdir -p /tmp/opencode/upnew
git -C ~/caelestia archive d88fc0a1 | tar -x -C /tmp/opencode/upnew
diff -rq /tmp/opencode/upnew shell/upstream | wc -l   # expect 0
test ! -e shell/upstream/.git && echo "no .git"
```

- [x] **Step 5: Commit**

```bash
git add docs/superpowers/plans/2026-12-01-upstream-sync.md shell/upstream
git commit -m "chore: refresh shell/upstream to ~/caelestia@d88fc0a1 and add the sync plan"
```

---

### Task 1: Utilities width lerp (upstream `e2d12b9c`)

**Files:**
- Modify: `shell/modules/utilities/Wrapper.qml`
- Test: `tests/upstream_ports_test.sh`

**Interfaces:**
- Consumes: `visibilities.sidebar`, `visibilities.utilities`, `sidebarLerp` (already in the file)
- Produces: `readonly property bool showUtils`, `property real utilLerp`

- [x] **Step 1: Add the failing assertions**

Append to `tests/upstream_ports_test.sh`:

```bash
UTIL_WRAPPER="$SHELL_DIR/modules/utilities/Wrapper.qml"
grep -qF 'property real utilLerp: showUtils ? 0 : 1' "$UTIL_WRAPPER" \
    && pass "utilities keep their width while the sidebar is open" \
    || fail "utilities lerp to zero width when the sidebar is already open (upstream e2d12b9c)"
grep -qF 'Math.min(sidebarLerp, Math.max(0, utilLerp))' "$UTIL_WRAPPER" \
    && pass "the utilities width lerp is clamped to the sidebar progress" \
    || fail "the utilities width lerp is not clamped (upstream e2d12b9c)"
```

- [x] **Step 2: Run the suite to see them fail**

Run: `bash tests/upstream_ports_test.sh`
Expected: two FAIL lines.

- [x] **Step 3: Apply the port**

In `Wrapper.qml`, replace:

```qml
    readonly property bool shouldBeActive: visibilities.sidebar || (visibilities.utilities && Config.utilities.enabled && !(visibilities.session && Config.session.enabled))
```

with:

```qml
    readonly property bool showUtils: visibilities.utilities && Config.utilities.enabled && !(visibilities.session && Config.session.enabled)
    readonly property bool shouldBeActive: visibilities.sidebar || showUtils
```

Replace the `sidebarLerp` declaration block with the version adding `property real utilLerp: showUtils ? 0 : 1`, replace `implicitWidth:` with:

```qml
    implicitWidth: {
        const a = sidebar.width * (1 - sidebar.offsetScale) * horizontalStretch;
        const b = Tokens.sizes.utilities.width;
        const t = Math.min(sidebarLerp, Math.max(0, utilLerp));
        return a * t + b * (1 - t);
    }
```

and add `Behavior on utilLerp { Anim {} }` next to the existing `sidebarLerp` behavior.

- [x] **Step 4: Run the suites**

Run: `bash tests/upstream_ports_test.sh && bash tests/run.sh`
Expected: all PASS, `0 failed`.

- [x] **Step 5: Commit**

```bash
git add shell/modules/utilities/Wrapper.qml tests/upstream_ports_test.sh
git commit -m "fix(utilities): keep the utilities width while the sidebar is open (upstream e2d12b9c)"
```

---

### Task 2: Destroy completed nmcli processes (upstream `6e6577dd`)

**Files:**
- Modify: `shell/services/Nmcli.qml` (`component CommandProcess`, the `onExited` handler)
- Test: `tests/upstream_ports_test.sh`

**Interfaces:**
- Consumes: `processFinished`, `callbackCalled`, `handlePasswordRequired`, `isConnectionCommand`, `detectPasswordRequired`
- Produces: each `CommandProcess` destroyed after its callback runs

- [x] **Step 1: Add the failing assertions**

```bash
NMCLI="$SHELL_DIR/services/Nmcli.qml"
grep -qF 'proc.destroy();' "$NMCLI" \
    && pass "nmcli releases each completed process" \
    || fail "nmcli keeps completed processes alive (upstream 6e6577dd)"
perl -0777 -ne 'exit(($1 =~ /processFinished\(\);\s*proc\.destroy\(\);/) ? 0 : 1)' "$NMCLI" \
    && pass "nmcli emits processFinished before destroying the process" \
    || fail "nmcli destroys the process before emitting processFinished (upstream 6e6577dd)"
```

- [x] **Step 2: Run the suite to see them fail**

Run: `bash tests/upstream_ports_test.sh`
Expected: two FAIL lines.

- [x] **Step 3: Replace the `onExited` callback body**

In the `CommandProcess` component, replace the whole `Qt.callLater(() => { ... });` body with upstream's:

```qml
            Qt.callLater(() => {
                processFinished();
                proc.destroy();

                if (callbackCalled || !proc.callback)
                    return;

                const output = (stdoutCollector && stdoutCollector.text) ? stdoutCollector.text : "";
                const error = (stderrCollector && stderrCollector.text) ? stderrCollector.text : "";
                const success = exitCode === 0;
                const cmdIsConnection = isConnectionCommand(proc.cmdArgs);

                if (root.handlePasswordRequired(proc, error, output, exitCode))
                    return;

                const needsPassword = cmdIsConnection && root.detectPasswordRequired(error);

                if (!success && cmdIsConnection && root.pendingConnection) {
                    const failedSsid = root.pendingConnection.ssid;
                    root.connectionFailed(failedSsid);
                }

                callbackCalled = true;
                callback({
                    success: success,
                    output: output,
                    error: error,
                    exitCode: proc.exitCode,
                    needsPassword: needsPassword || false
                });
            });
```

- [x] **Step 4: Run the suites**

Run: `bash tests/run.sh`
Expected: `0 failed`.

- [x] **Step 5: Commit**

```bash
git add shell/services/Nmcli.qml tests/upstream_ports_test.sh
git commit -m "fix(services): destroy completed nmcli processes after their callback (upstream 6e6577dd)"
```

---

### Task 3: Override `LANGUAGE` in the nmcli/VPN environment (upstream `284d111f`)

**Files:**
- Modify: `shell/services/Nmcli.qml` (both `environment` blocks of `CommandProcess` and the monitor process)
- Modify: `shell/services/VPN.qml` (its `environment` block)
- Test: `tests/upstream_ports_test.sh`

**Interfaces:**
- Consumes: existing `LANG`/`LC_ALL` environment maps
- Produces: `LANGUAGE: "C.UTF-8"` in all three processes

- [x] **Step 1: Add the failing assertions**

```bash
grep -c 'LANGUAGE: "C.UTF-8"' "$NMCLI" | grep -q 2 \
    && pass "nmcli processes pin LANGUAGE" \
    || fail "nmcli processes inherit the user LANGUAGE (upstream 284d111f)"
grep -qF 'LANGUAGE: "C.UTF-8"' "$SHELL_DIR/services/VPN.qml" \
    && pass "the VPN process pins LANGUAGE" \
    || fail "the VPN process inherits the user LANGUAGE (upstream 284d111f)"
```

- [x] **Step 2: Run the suite to see them fail**

Run: `bash tests/upstream_ports_test.sh`
Expected: two FAIL lines.

- [x] **Step 3: Apply the three one-line additions**

In both `Nmcli.qml` environment maps and the `VPN.qml` map, extend:

```qml
                LANG: "C.UTF-8",
                LC_ALL: "C.UTF-8"
```

to:

```qml
                LANG: "C.UTF-8",
                LC_ALL: "C.UTF-8",
                LANGUAGE: "C.UTF-8"
```

- [x] **Step 4: Run the suites**

Run: `bash tests/run.sh`
Expected: `0 failed`.

- [x] **Step 5: Commit**

```bash
git add shell/services/Nmcli.qml shell/services/VPN.qml tests/upstream_ports_test.sh
git commit -m "fix(services): pin LANGUAGE for nmcli and VPN output (upstream 284d111f)"
```

---

### Task 4: Bluetooth uses `paired`, not `bonded` (upstream `fb870e26`)

**Files:**
- Modify: `shell/modules/bar/popouts/Bluetooth.qml:157`
- Modify: `shell/modules/nexus/pages/BluetoothPage.qml` (saved list filter and status text)
- Modify: `shell/modules/nexus/pages/bluetooth/BluetoothPairing.qml` (filter, sort, page-level `pairingDevice`)
- Modify: `shell/modules/nexus/pages/bluetooth/BtDeviceInfo.qml:24`
- Test: `tests/upstream_ports_test.sh`

**Interfaces:**
- Consumes: `BluetoothDevice.paired`, `.pairing`, `.connected`, `.address`, `.state`, `BluetoothDeviceState`
- Produces: no `bonded` reference in any fork QML

- [x] **Step 1: Add the failing assertions**

```bash
BT_POPOUT="$SHELL_DIR/modules/bar/popouts/Bluetooth.qml"
BT_PAGE="$SHELL_DIR/modules/nexus/pages/BluetoothPage.qml"
BT_INFO="$SHELL_DIR/modules/nexus/pages/bluetooth/BtDeviceInfo.qml"

grep -qF 'device.modelData.paired' "$BT_POPOUT" \
    && pass "the bluetooth popout shows disconnect for paired devices" \
    || fail "the bluetooth popout checks a non-existent bonded property (upstream fb870e26)"
grep -qF 'd.paired || (d.connected && !d.pairing)' "$BT_PAGE" \
    && pass "the saved list keeps connected, not-yet-paired devices" \
    || fail "the saved list filters on a non-existent bonded property (upstream fb870e26)"
grep -qF '!d.paired' "$SHELL_DIR/modules/nexus/pages/bluetooth/BluetoothPairing.qml" \
    && pass "the pairing list excludes paired devices" \
    || fail "the pairing list filters on a non-existent bonded property (upstream fb870e26)"
grep -qF 'device.paired' "$BT_INFO" \
    && pass "device info reports the paired state" \
    || fail "device info checks a non-existent bonded property (upstream fb870e26)"
! grep -rqF 'bonded' "$SHELL_DIR/modules/bar/popouts/Bluetooth.qml" "$BT_PAGE" "$BT_INFO" "$SHELL_DIR/modules/nexus/pages/bluetooth/BluetoothPairing.qml" \
    && pass "no fork QML references the removed bonded property" \
    || fail "a fork QML file still references bonded"
```

Also delete the now-wrong `bonded` assertions from the existing `72f60b1d`/`cb43fc71` block if they mention the word (they assert `deviceName`, so they stay).

- [x] **Step 2: Run the suite to see them fail**

Run: `bash tests/upstream_ports_test.sh`
Expected: FAIL lines for `paired`.

- [x] **Step 3: Apply the port**

- Popout: `active: device.modelData.bonded` → `active: device.modelData.paired`.
- Saved list: `filter(d => d.bonded).sort(...)` → `filter(d => d.paired || (d.connected && !d.pairing)).sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name) || a.address.localeCompare(b.address))`.
- Saved-list status text: replace the single expression with the block below (fork keeps `qsTr`, adds the transient states):

```qml
                            text: {
                                const m = device.modelData;
                                if (!m)
                                    return "";
                                if (m.state === BluetoothDeviceState.Connecting)
                                    return qsTr("Connecting…");
                                if (m.state === BluetoothDeviceState.Disconnecting)
                                    return qsTr("Disconnecting…");
                                if (!device.connected)
                                    return qsTr("Saved");
                                return m.batteryAvailable ? qsTr("Connected • %1").arg(Strings.percent(m.battery)) : qsTr("Connected");
                            }
```

- Pairing page: add `property BluetoothDevice pairingDevice` under `adapter`, add the page-level `Connections { target: root.pairingDevice; function onPairedChanged() { if (root.pairingDevice.paired) root.nState.closeSubPage(); } }`, change the filter to `!d.paired` and append `|| a.address.localeCompare(b.address)` to the sort, drop `property bool wasPairing` and the per-delegate `Connections`, and set `root.pairingDevice = newDevice.modelData;` in `onClicked` before `pair()`.
- Device info: `device.bonded ? qsTr("Paired") : qsTr("Not paired")` → `device.paired ? ...`.

- [x] **Step 4: Run the suites**

Run: `bash tests/run.sh`
Expected: `0 failed`.

- [x] **Step 5: Commit**

```bash
git add shell/modules/bar/popouts/Bluetooth.qml shell/modules/nexus/pages/BluetoothPage.qml shell/modules/nexus/pages/bluetooth/BluetoothPairing.qml shell/modules/nexus/pages/bluetooth/BtDeviceInfo.qml tests/upstream_ports_test.sh
git commit -m "fix(bluetooth): use the paired property Quickshell exposes (upstream fb870e26)"
```

---

### Task 5: Suppress the title animation on distant changes (upstream `1e44367c`)

**Files:**
- Modify: `shell/modules/bar/components/ActiveWindow.qml`
- Test: `tests/upstream_ports_test.sh`

**Interfaces:**
- Consumes: `root.current.text`, `elidedText`, `title2`/`text1` swap (existing)
- Produces: `function levenshteinGreaterThan(first, second, threshold)`, `property bool animateTitleChange`

- [x] **Step 1: Add the failing assertions**

```bash
AW="$SHELL_DIR/modules/bar/components/ActiveWindow.qml"
grep -qF 'function levenshteinGreaterThan(' "$AW" \
    && pass "the active window measures title distance" \
    || fail "the active window animates every title change (upstream 1e44367c)"
grep -qF 'root.animateTitleChange = root.levenshteinGreaterThan(root.current.text, elidedText, 2)' "$AW" \
    && pass "the active window disables the animation for distant titles" \
    || fail "the title distance is not applied (upstream 1e44367c)"
grep -qF 'enabled: root.animateTitleChange' "$AW" \
    && pass "the title opacity animation honours the distance guard" \
    || fail "the title opacity animation ignores the distance guard"
```

- [x] **Step 2: Run the suite to see them fail**

Run: `bash tests/upstream_ports_test.sh`
Expected: three FAIL lines.

- [x] **Step 3: Apply the port**

Add upstream's `levenshteinGreaterThan` implementation verbatim (banded Levenshtein, early exit when the row minimum exceeds the threshold) above `clip: true`, add `property bool animateTitleChange: true`, set it as the first line of `onTextChanged`, and make the existing opacity behaviour `enabled: root.animateTitleChange && root.animationsReady` (the fork already guards with `animationsReady`; keep both, the new flag first).

- [x] **Step 4: Run the suites**

Run: `bash tests/run.sh`
Expected: `0 failed`.

- [x] **Step 5: Commit**

```bash
git add shell/modules/bar/components/ActiveWindow.qml tests/upstream_ports_test.sh
git commit -m "feat(bar): skip the title animation for distant changes (upstream 1e44367c)"
```

---

### Task 6: Localised PAM messages (upstream `a1cceed4`)

**Files:**
- Modify: `shell/modules/lock/Pam.qml` (lock message, password error, per-context message)
- Modify: `shell/modules/lock/center/StateMessage.qml`
- Test: `tests/upstream_ports_test.sh`

**Interfaces:**
- Consumes: `Pam.onPamMessage`, `Pam.onError`, `PamError.toString`, `responseRequired`
- Produces: `root.passwordErrorMessage`, `ctx.message`/`ctx.errorMessage`, no English-text matching

- [x] **Step 1: Add the failing assertions**

```bash
PAM="$SHELL_DIR/modules/lock/Pam.qml"
SM="$SHELL_DIR/modules/lock/center/StateMessage.qml"
grep -qF 'onPamMessage:' "$PAM" \
    && pass "lock messages come from the PAM signal, not English text matching" \
    || fail "lock messages still match English text (upstream a1cceed4)"
grep -qF '!responseRequired && message' "$PAM" \
    && pass "prompt messages are not shown as lock errors" \
    || fail "PAM prompt messages leak into the lock message (upstream a1cceed4)"
grep -qF 'pam.passwordErrorMessage' "$SM" \
    && pass "the lock screen shows the PAM error string" \
    || fail "the lock screen ignores PAM errors (upstream a1cceed4)"
! grep -qF 'startsWith("The account is locked")' "$PAM" \
    && pass "the English lockout matcher is gone" \
    || fail "the English lockout matcher is still present"
```

- [x] **Step 2: Run the suite to see them fail**

Run: `bash tests/upstream_ports_test.sh`
Expected: FAIL lines for the PAM signals.

- [x] **Step 3: Apply the port**

The fork's `Pam.qml` is a single `Scope` with two `PamContext`s (`passwd`, `fprint`); upstream's commit targets its wrapper objects, so adapt:

- Root: add `property string passwordErrorMessage: ""` after `lockMessage`; in `handleKey`, set `lockMessage = ""` before `passwd.start()`.
- `passwd`: replace `onMessageChanged` with

```qml
        onPamMessage: {
            if (!responseRequired && message)
                root.lockMessage = root.lockMessage ? `${root.lockMessage}\n${message}` : message;
        }

        onActiveChanged: {
            if (active)
                root.passwordErrorMessage = "";
        }

        onError: error => {
            root.passwordErrorMessage = PamError.toString(error);
        }
```

- `fprint`: add `property string errorMessage: ""`, a `onActiveChanged` that clears it, and `onError: error => errorMessage = PamError.toString(error)`; leave its `message` property alone.
- In `StateMessage.qml`, use `pam.fprint.message || pam.fprint.errorMessage`, `pam.face.message || pam.face.errorMessage`, and `pam.lockMessage || pam.passwordErrorMessage` in the three error rows.

- [x] **Step 4: Run the suites**

Run: `bash tests/run.sh`
Expected: `0 failed`.

- [x] **Step 5: Commit**

```bash
git add shell/modules/lock/Pam.qml shell/modules/lock/center/StateMessage.qml tests/upstream_ports_test.sh
git commit -m "fix(lock): take PAM messages from the signal instead of English text (upstream a1cceed4)"
```

---

### Task 7: Idle inhibit flag (upstream `374d3ce3`)

**Files:**
- Modify: `shell/modules/IdleMonitors.qml:14`
- Test: `tests/upstream_ports_test.sh`

**Interfaces:**
- Consumes: `IdleInhibitor.enabled` (fork singleton, same flag the utilities card and IPC toggle)
- Produces: idle monitors disabled while the user holds the inhibitor

- [x] **Step 1: Add the failing assertion**

```bash
IM="$SHELL_DIR/modules/IdleMonitors.qml"
grep -qF '!IdleInhibitor.enabled' "$IM" \
    && pass "the idle inhibitor disables idle monitors" \
    || fail "the idle inhibitor toggle is ignored by IdleMonitors (upstream 374d3ce3)"
```

- [x] **Step 2: Run the suite to see it fail**

Run: `bash tests/upstream_ports_test.sh`
Expected: one FAIL line.

- [x] **Step 3: Apply the port**

```qml
    readonly property bool enabled: !IdleInhibitor.enabled && (!GlobalConfig.general.idle.inhibitWhenAudio || !Players.list.some(p => p.isPlaying))
```

- [x] **Step 4: Run the suites**

Run: `bash tests/run.sh`
Expected: `0 failed`.

- [x] **Step 5: Commit**

```bash
git add shell/modules/IdleMonitors.qml tests/upstream_ports_test.sh
git commit -m "fix(daemons): honour the idle inhibitor flag in idle monitors (upstream 374d3ce3)"
```

---

### Task 8: Visualiser centre gap (upstream `7188d480`)

**Files:**
- Modify: `shell/plugin/src/Caelestia/Internal/visualiserbars.hpp`
- Modify: `shell/plugin/src/Caelestia/Internal/visualiserbars.cpp`
- Modify: `shell/plugin/src/Caelestia/Config/backgroundconfig.hpp` (`BackgroundVisualiser`)
- Modify: `shell/modules/background/Visualiser.qml`
- Test: `tests/upstream_ports_test.sh`

**Interfaces:**
- Consumes: `VisualiserBars` (fork namespace `caelestia::internal`), `Config.background.visualiser.*`
- Produces: `centerGap` property; `drawSide` splits the width as `(1 - centerGap) / 2` per side

- [x] **Step 1: Add the failing assertions**

```bash
VB_HPP="$SHELL_DIR/plugin/src/Caelestia/Internal/visualiserbars.hpp"
VB_CPP="$SHELL_DIR/plugin/src/Caelestia/Internal/visualiserbars.cpp"
BGC="$SHELL_DIR/plugin/src/Caelestia/Config/backgroundconfig.hpp"
VIS="$SHELL_DIR/modules/background/Visualiser.qml"

grep -qF 'CONFIG_PROPERTY(qreal, centerGap, 0.2)' "$BGC" \
    && pass "the visualiser default keeps the 0.4/0.6 split" \
    || fail "centerGap is missing or has a non-neutral default (upstream 7188d480)"
grep -qF 'Q_PROPERTY(qreal centerGap' "$VB_HPP" \
    && pass "VisualiserBars exposes centerGap" \
    || fail "VisualiserBars has no centerGap property (upstream 7188d480)"
grep -qF 'const qreal sideWidth = w * (1.0 - m_centerGap) / 2.0;' "$VB_CPP" \
    && pass "the side width uses the configured gap" \
    || fail "the side width is still hardcoded at 0.4 (upstream 7188d480)"
grep -qF 'centerGap: Config.background.visualiser.centerGap' "$VIS" \
    && pass "the visualiser passes the configured gap" \
    || fail "the visualiser does not pass centerGap (upstream 7188d480)"
```

- [x] **Step 2: Run the suite to see them fail**

Run: `bash tests/upstream_ports_test.sh`
Expected: four FAIL lines.

- [x] **Step 3: Apply the port**

- `backgroundconfig.hpp`: add `CONFIG_PROPERTY(qreal, centerGap, 0.2)` after `spacing`.
- `visualiserbars.hpp`: add the `Q_PROPERTY`, getter/setter declarations, `centerGapChanged()` signal and `qreal m_centerGap = 0.2;`.
- `visualiserbars.cpp`: add getter/setter (with `qFuzzyCompare(m_centerGap + 1.0, centerGap + 1.0)`), change `sideWidth`/`sideOffset` to the upstream formulas, and take the `qFuzzyCompare` `+ 1.0` form for rounding/spacing while you are there (zero-valued floating compares otherwise always differ).
- `Visualiser.qml`: add `centerGap: Config.background.visualiser.centerGap` to the `VisualiserBars` block.

- [x] **Step 4: Build the plugin**

Run: `./install.sh --build` (may need `sudo`; the user runs that step).
Expected: build succeeds, `tests/run.sh` unaffected.

> **Install ordering is a hard prerequisite, not a nicety.** The local build
> (`cmake --build build`) succeeded, but installing into
> `/usr/lib/qt6/qml/Caelestia/lib/` needs root, so it stayed pending. Deploying
> `Visualiser.qml` against the older installed plugin made the *whole*
> `Background` layer fail to load (`Type Visualiser unavailable` →
> `Type Background unavailable`): `centerGap` is resolved against the statically
> known C++ config type at load time, so a `?? 0.2` fallback does **not** rescue
> it. Install the plugin (`sudo ./install.sh --build`) *before* deploying the
> QML, or the wallpaper and every background layer disappear.

- [x] **Step 5: Run the suites**

Run: `bash tests/run.sh`
Expected: `0 failed`.

- [x] **Step 6: Commit**

```bash
git add shell/plugin/src/Caelestia/Internal/visualiserbars.hpp shell/plugin/src/Caelestia/Internal/visualiserbars.cpp shell/plugin/src/Caelestia/Config/backgroundconfig.hpp shell/modules/background/Visualiser.qml tests/upstream_ports_test.sh
git commit -m "feat(visualiser): configurable centre gap (upstream 7188d480)"
```

---

### Task 9: Gate, deploy and verify live

**Files:** none new.

- [ ] **Step 1: Full gate**

Run: `bash tests/run.sh`
Expected: `0 failed`.

- [ ] **Step 2: Deploy the QML**

**First** `sudo ./install.sh --build` (the `centerGap` plugin must be installed, or `Background` fails to load — see Task 8 Step 4).

Run: `./install.sh --update --no-install --on-conflict keep --non-interactive`
Then `diff -q` every file this plan touched between `shell/` and `~/.config/quickshell/caelestia/`.

- [ ] **Step 3: Restart and read the log**

Run: `pkill -x qs`, relaunch, `grep -E 'Configuration Loaded'`; expect no `Type .* unavailable`, `is not defined`, `Unable to assign`, `ReferenceError`.

- [ ] **Step 4: Behaviour checks**

- Bluetooth popout: a paired device shows its disconnect control; Nexus "Saved devices" is non-empty when a device is paired; pairing a new device closes the sub-page on success.
- Visualiser: bars render with a visible centre gap, and no audio spikes overlap the middle.
- Lock screen: `PAM` messages appear on a failed password; the English lockout text is gone (no lockout to test — verify by signal wiring only).
- Utilities: opening the sidebar while the utilities panel is open no longer collapses it to zero width.
- Idle: `qs ipc call idleInhibitor toggle` + `idleInhibitor isEnabled` still work; no idle monitor fires while enabled.

- [ ] **Step 5: Commit the verification note**

Append a short entry to `.superpowers/sdd/2026-11-20-widget-surfaces/progress.md` or a new ledger file `docs/superpowers/plans/2026-12-01-upstream-sync-notes.md`, then commit it.

---

## Self-Review

- **Spec coverage:** all 18 commits classified; 8 ported (Tasks 1–8), 4 deferred with reasons (`f6fd2ae2`, `9a60cc0b`, `a1a2be81`, `77a7e1e7`), 6 skipped (CI/nix/README/`0e6da612`/`3605357e`).
- **Type consistency:** `centerGap` is `qreal` in C++ and a `Config` property in QML; `paired` is the Quickshell `BluetoothDevice` property throughout; `onPamMessage` is the `Pam` signal name used in both places.
- **Known gaps, documented:** `f6fd2ae2` (face auth) is a breaking feature that needs a new PAM asset and config; the multimedia and shader clusters need plugin modules this fork does not build; the fork's `bluetooth` bar popout and Nexus pages are rewritten, so the port keeps the fork's layout and only changes the filter/state logic.
