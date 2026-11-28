# Future Agent Guide to this Quickshell Configuration

Welcome, future AI agent! 
This `AGENT.md` file contains a brain-dump of all the specific architectural choices, engine bugs, and workarounds implemented in this Quickshell configuration (specifically concerning QML, Mpris, and Pipewire). Read this carefully before touching the Media or Sound widgets to avoid introducing regressions.

## 1. QML Declarative Array Bugs (CRITICAL)
**Issue:** In Quickshell 0.11, binding a QML property directly to a C++ list value from the backend services (like `Mpris.players.values` or `Pipewire.nodes.values`) **will break**. The QML engine often fails to detect when these arrays mutate under the hood. For example, if you plug in a new speaker or open a new music player, the widget will permanently freeze on the old data and never update. 
**Solution:** Do **not** use declarative bindings for these arrays. Instead, use a strict imperative `Timer` loop (e.g. `interval: 250` or `200`) to constantly poll the values and manually push them into your QML properties. Check `Media.qml` and `SoundWidget.qml` to see this pattern in action.

## 2. Pipewire `audio-src` and Spotify Heuristic
**Issue:** Browsers and CEF wrappers (especially Spotify on Linux) are notorious for spawning audio streams lazily named `audio-src` or `Playback`. Furthermore, Quickshell's 0.11 `PwNode` implementation doesn't directly expose the `client` properties for these streams, effectively masking the identity of the application playing the audio.
**Solution:** `SoundWidget.qml` uses a smart heuristic. 
1. It tries to pull `application.process.binary` from the Pipewire client if possible.
2. If the stream defaults to the generic `audio-src` tag, the widget explicitly cross-references the running `Mpris` players to check if Spotify is active. If so, it manually flags the generic `audio-src` as "spotify", enabling the correct UI icon and label. **Do not block `audio-src`**.

## 3. MPRIS Cross-Referencing in SoundWidget
**Issue:** Applications like Brave and Chrome embed their active media title (like YouTube video names) natively into the Pipewire stream (`media.name`). Applications like Spotify and VLC do **not** do this, meaning their volume slider would normally just show "Spotify" instead of the song name.
**Solution:** The SoundWidget dynamically scans all active `Mpris.players.values`. If the Pipewire application name (e.g. "spotify") matches an MPRIS player's identity, the Sound widget steals the `trackTitle` directly from MPRIS and maps it onto the Pipewire volume slider.

## 4. Ghost Media Player Filtering
**Issue:** Quickshell's Mpris service often registers "ghost" media players (e.g., when a browser is open but not actually playing any media). If rendered, these show up as broken, empty widgets with no track titles.
**Solution:** `Media.qml` relies on a strict `isValidPlayer(p)` filter that ensures `trackTitle` or a valid fallback actually exists. Furthermore, `busName` is frequently unpopulated by Quickshell, so the Media module relies exclusively on `desktopEntry` and `identity` combined into a unique PID string to track state over time.

## 5. UI Structure Preferences
- The user prefers highly integrated, unified popups.
- For example, `SoundWidget.qml` displays the per-application volume sliders directly inside the main dropdown view alongside the master volume and device pickers, avoiding the use of nested sub-pages. 
- Ensure that text headings use `Theme.colors.textPrimary` for high visibility and contrast.

---

## 6. Clipboard Architecture & `cliphist` Traps (CRITICAL)

### Trap 1: `cliphist wipe -older-than` DOES NOT EXIST (Database Nuke Bug)
- **What happened:** In `cliphist 0.7.0`, `wipe` does NOT accept `-older-than` or duration flags. 
- **The failure:** Running `cliphist wipe -older-than 72h` silently discards the unrecognized argument and executes `Wipe()` unconditionally, instantly wiping the user's entire clipboard history database (`db.sqlite3`).
- **Fix / Rule:** **NEVER run `cliphist wipe -older-than`**. Clipboard retention is controlled by configuring max items in `~/.config/cliphist/config` (e.g., `max-items 10000`, `max-dedupe-search 200`), not via timed wipes.

### Trap 2: Subshell Variable Expansion in Quickshell Process Commands
- **What happened:** When executing inline bash scripts inside a QML `Process { command: ["bash", "-c", "..."] }`, variables like `[ -z "$id" ]` inside double-quoted command strings expand during QML/shell compilation into `[ -z "" ]`, evaluating as true for every single iteration and dropping clips.
- **Fix / Rule:** Do not write long inline bash scripts inside QML `Process` commands. Put extraction/parsing scripts into standalone executable shell scripts (e.g., [`modules/clipboard/get_clips.sh`](file:///home/abhay/.config/quickshell/modules/clipboard/get_clips.sh)) and run that directly.

### Trap 3: Wayland Layer-Shell Surfaces & Multi-Monitor (`Super + O` on Wrong Display)
- **What happened:** Layer-shell surfaces (`PanelWindow`) in Wayland are permanently attached to a specific `wl_output` (monitor) at creation time. You cannot dynamically move an existing `PanelWindow` between monitors at runtime.
- **The failure:** If `IpcHandler` is attached to a monitor-0 widget instance, triggering `Super + O` toggles the window on monitor 0 (eDP-1) even when the user is actively working on an external display (HDMI-A-1).
- **Fix / Rule:** 
  1. Instantiate `ClipboardWidget` inside `Variants { model: Quickshell.screens }` so every output has its own layer-shell instance.
  2. Put the `IpcHandler` at the root (`ShellRoot` in `shell.qml`).
  3. On trigger, query `Hyprland.focusedMonitor.name` (or `hyprctl monitors -j`), find the corresponding `ClipboardModule` instance for that screen, and toggle that specific widget.

### Trap 4: Reactive Selection Lag / Out-of-Sync Inspector
- **What happened:** Clicking an item on the left showed the previously clicked item on the right.
- **The failure:** Twofold:
  1. Declaratively binding `selectedItem` to `filteredHistory[selectedIndex]` creates a multi-tick delay in QML's binding evaluator.
  2. Spawning asynchronous processes (`cliphist decode <id>`) without correlation IDs causes responses from older, slower decode operations to finish *after* newer ones, clobbering the preview text.
- **Fix / Rule:** Use an atomic `selectItem(index)` function that updates `selectedIndex` and `currentItem` simultaneously. Attach a property `property string itemId: ""` to `previewProc`, and in `onStreamFinished`, only accept the output if `previewProc.itemId === currentItem.id`.

### Trap 5: `ScrollView` + `ColumnLayout` vs. `ListView` Auto-scrolling
- **What happened:** Navigating with keyboard arrows scrolled the focus index past item 6/7, but the left list view didn't scroll into view, leaving the highlighted delegate hidden off-screen while the right pane changed.
- **Fix / Rule:** Do not use `ScrollView` + `ColumnLayout` with `Repeater` for navigable lists. Use a proper `ListView` and explicitly invoke `clipListView.positionViewAtIndex(selectedIndex, ListView.Contain)` on selection change.

### 7. User Aesthetic & Interaction Preferences for Clipboard
- **Minimal, non-boxy, dark matte styling:** `#09090D` background, subtle borders (`#18FFFFFF`), no bulky buttons ("Copy", "Delete", "Clear", "Refresh").
- **Keyboard-first interaction:**
  - `Super + O` to open/toggle on currently focused monitor.
  - `←` / `→`: Cycle categories (`All`, `Text`, `Images`, `Code`, `Links`).
  - `↑` / `↓`: Move selection through list items with auto-scrolling.
  - `Enter`: Copy selected item to clipboard via `wl-copy` and dismiss.
  - `/`: Activate search input filter (`Esc` to dismiss search or close).
  - `Esc`: Close widget.
- **Metadata layout:**
  - Thumbnails for images; `</>` monospace icon for code; `󰌹` for links; `󰅍` for text.
  - Timestamps (`now`, `5m`, `2h`, `1d`) must be small (`font.pixelSize: 9`) and placed on the **far right edge** of each row.
  - Right pane shows full monospace/sans text preview or aspect-fit image preview with resolution/file size overlay.

---

## 8. Sound Widget & Pipewire Audio Streams Fixes

### Duplicate Audio Streams for Single App / Browser
- **What happened:** Browsers like Zen/Firefox create multiple Pipewire stream nodes (e.g. one primary active playback stream and one or more idle/suspended placeholder streams like `media.name = "AudioStream"`, or one-off notification bursts).
- **The failure:** `SoundWidget.qml` looped through all nodes with `isStream && isSink` and pushed each into `appStreams` blindly. Consequently, a single application showed up 2–3 times in the volume popup.
- **Fix / Rule:** In `SoundWidget.qml`:
  1. Sort candidate stream nodes prioritizing active/uncorked and rich-media streams over corked/generic placeholders.
  2. Filter out one-off notification role streams (`media.role === "notification"`).
  3. Aggregate by unique process identity `binary:pid` (or `appName`), keeping only the primary audio stream per process and discarding suspended/corked placeholder streams (`isCorked && mediaName === "audiostream"`).

### Wrong / Missing Application Icons
- **What happened:**
  1. Pipewire process binaries often report names like `zen-bin` or `Zen`. In `AppIcons.qml`, queries for `zen-bin` or `zen` returned `image://icon/zen` or `image://icon/zen-bin`, which do not exist in standard icon themes (the standard desktop icon is `zen-browser`).
  2. The system GTK icon theme was set to `Adwaita` (which lacks third-party application icons like `spotify.svg`, `brave-desktop.svg`, etc.), whereas the complete `Papirus` icon theme is installed.
- **Fix / Rule:**
  1. Updated `services/AppIcons.qml` to map `zen`, `zen-browser`, and `zen-bin` (and any key containing `"zen"`) directly to `"zen-browser"`.
  2. Updated GTK-3 settings (`~/.config/gtk-3.0/settings.ini`) and gsettings (`org.gnome.desktop.interface icon-theme`) to `Papirus`, where all application icons (`spotify`, `zen-browser`, `discord`, `brave-desktop`, etc.) resolve cleanly via `image://icon/`.

---

## 9. Clipboard Item Deletion

### Delete Mechanism (`cliphist delete` syntax)
- `cliphist delete` expects input on `stdin` matching the full line representation or exact item format from `cliphist list`.
- Feeding just an ID or passing the ID as a CLI argument will NOT work and can hang waiting on stdin.
- Safe deletion is handled via [`modules/clipboard/delete_clip.sh`](file:///home/abhay/.config/quickshell/modules/clipboard/delete_clip.sh):
  `cliphist list | awk -v id="$ID" '$1 == id' | cliphist delete`
- It also cleans up any decoded image thumbnail cache in `/tmp/quickshell_cliphist/${ID}.png` and strips the entry from `~/.cache/cliphist/timestamps.tsv`.
- In [`ClipboardWidget.qml`](file:///home/abhay/.config/quickshell/modules/clipboard/ClipboardWidget.qml):
  - Keyboard: Pressing `Delete` or `Backspace` (when not actively searching) deletes the currently highlighted item immediately and updates the UI model in-place.
  - Mouse: A sleek delete `󰅖` button appears on the right side of the row on hover / selection. Clicking it immediately deletes that specific item.

---

## 10. Large Clipboard Payload Preview Freezes

### Issue
- Items copied to clipboard can be several megabytes large (e.g. huge JSON dumps, bulk track IDs, logs, minified bundles).
- Decoding and pumping 3MB+ of text into a QML `TextArea` freezes the Quickshell UI thread completely while layout and font metrics calculate word wrapping.

### Solution
- Created [`modules/clipboard/decode_preview.sh`](file:///home/abhay/.config/quickshell/modules/clipboard/decode_preview.sh).
- It caps the preview payload to the first 20,000 characters using `head -c` (<15ms response time) and appends `[... Truncated for preview. Press Enter to copy full content ...]`.
- Copying via <kbd>Enter</kbd> or double-click still invokes full `cliphist decode "$id" | wl-copy`, copying 100% of the payload to the system clipboard without truncation.
