# DiRT 3 Launcher for Apple Silicon

Play **DiRT 3 Complete Edition** on Apple silicon with your existing 32-bit Mac copy. This independent, open-source launcher is a macOS compatibility layer for the original Intel Mac port. It uses mac32 dynamic recompilation to run the 32-bit game files from your installation. [mac32 compatibility runtime](https://github.com/Shagulka/mac32)

Codemasters developed DiRT 3. Feral Interactive developed and published the Mac port. [Original Mac game credits](https://www.feralinteractive.com/en/readmes/dirt3/latest/steam/)

**[Download the latest release for macOS](https://github.com/PipeKnight/dirt3-apple-silicon-launcher/releases/latest)**

## What you need

- An Apple silicon Mac running macOS 15 or later with Rosetta installed.
- An installed 32-bit Mac copy of **DiRT 3 Complete Edition**.

| Mac edition | Version | Build |
| --- | --- | --- |
| Standalone | 1.0 | `85186.17625.4091` |
| Steam | 1.0.3 | `92701.18470.3` |

On an Apple M4 running macOS 15.7.7, the standalone edition completed a single-player rally and reloaded a saved profile. The Steam edition ran a Finland Time Trial with keyboard controls and completed the Aspen benchmark. [Compatibility notes](findings.md) · [Steam test results](https://github.com/PipeKnight/dirt3-apple-silicon-launcher/releases/tag/v0.2.0)

## What's new in 1.0.0

The launcher now handles common memory and thread operations directly in 32-bit code and takes a shorter path for many calls into macOS. These changes, adapted from [Jayson Virissimo’s work on mac32](findings.md#runtime-changes-in-100), apply automatically. They preserve your graphics settings and save locations.

On MacBook displays with a camera housing, the launcher also checks the position of the game window after macOS finishes switching to full screen. If the bottom edge has slipped off the display, the launcher asks macOS to bring it back into view.

## Install and play

1. Download `DiRT-3-Launcher-macOS-arm64.dmg`, open it and drag **DiRT 3 Launcher.app** into **Applications**.
2. For the Steam edition, open Steam, sign in and keep it running while you play.
3. Open **DiRT 3 Launcher** and click **Play**. The launcher looks in Applications and the default Steam library. If your copy is elsewhere, click **Choose Game…** and select **DiRT 3 Complete Edition.app**.

Keep the Steam installation's `Dirt3Data` folder beside the Mac app. The `dirt3_game.exe` file inside that folder is the Windows executable.

The GitHub download is ad-hoc signed. If macOS says it cannot verify the developer when you first open the launcher, use **System Settings → Privacy & Security → Open Anyway** for this app. [Apple's instructions](https://support.apple.com/en-us/102445)

### Play from RecompLauncher

Use the macOS ZIP release with RecompLauncher. In **Easy Setup**, drop your existing `DiRT 3 Complete Edition.app` or choose the folder containing it. Easy Setup checks the Mac bundle ID. The launcher then checks for a readable 32-bit game executable. These checks do not verify every game file. **Play** then starts the game directly. For the Steam edition, keep Steam open and signed in.

In the game's RecompLauncher settings you can choose the display mode, skip or play startup videos, and enable or disable DualSense adaptive triggers. The default choices use your existing DiRT 3 Launcher preferences.

#### Save backups on the Mac Steam edition

1. In RecompLauncher, open DiRT 3's settings and find **Steam Save Storage**.
2. Choose **Import from Steam Cloud into RecompLauncher** to copy your existing profiles. Keep Steam open, signed in to the right account, and let Steam Cloud finish syncing before you press **Play**. Import runs only while the RecompLauncher save folder is empty.
3. Choose **RecompLauncher backups** to play using the imported profiles, or select it from the start to create a fresh profile. After a session, use the game's **Saves** tab in RecompLauncher to view and restore its backups.

Progress in the RecompLauncher copy stays separate from Steam Cloud. **Steam Cloud (original)** returns you to the original Steam profiles and is the default. The DMG launcher and the standalone edition continue to use their existing save locations.

#### Custom liveries on the Mac Steam edition

In RecompLauncher, open **Mods** and install a single-slot livery from [GameBanana](https://gamebanana.com/games/5199), such as [SLASH DRIVE for the Ford RS200](https://gamebanana.com/mods/243076). Start the game and select the matching car and slot. The loader looks for a `cars` folder, including inside a `DiRT 3` wrapper. Only matching PSSG textures for one existing car and slot are supported.

For [RallyGamer](https://www.rallygamer.com/downloads/dirt3/cars/liveries), choose **Open Liveries Folder** in settings and put the ZIP there. Flat ZIPs must contain all four high-resolution textures for one slot. Use **High** vehicle detail. You can also add a folder per pack with the original `cars/models/…` paths.

The first valid pack in name order wins if several replace the same slot. Restart the game after changing packs. Choose **Custom Liveries → Use original liveries** to disable them all. The launcher reads replacements from a temporary folder and leaves the Steam installation unchanged. Use packs from authors you trust.

## Graphics and startup videos

Change render resolution, VSync, multisampling (MSAA) and other graphics settings in **Options → Graphics Options** in the game. On Retina displays, the launcher includes compatible scaled modes and keeps the original 640 × 480 setting selectable. The game uses the desktop refresh rate. To change it, select a rate in **System Settings → Displays** before launching. [Feral's graphics guide](https://www.feralinteractive.com/en/readmes/dirt3/latest/steam/)

Select **Run in a window** in the launcher before pressing **Play** to start in a regular macOS window. Clear it to start full screen. The macOS pointer remains movable while the game is focused. [Original Mac windowed-mode instructions](https://www.feralinteractive.com/en/faqs/dirt3/latest/steam/)

If the steering wheel is static in cockpit view with the Low graphics preset, set **Options → Graphics Options → Detail → Distant Vehicles** to **Medium**. This setting also controls driver detail. [Original game discussion](https://steamcommunity.com/app/321040/discussions/1/611702631210247249/)

During play, press **F9** to toggle the performance overlay in the lower-left corner. It shows FPS, frame interval and 1% low over the last five seconds. The displayed CPU core count estimates capacity from the busiest CPU sample in the last five seconds. It rounds up to an even count with a minimum of two. The CPU percentage uses that count as its denominator. CPU `ms` is time per frame summed across the process's threads. The GPU percentage is device-wide. GPU `ms` is the time measured for a sampled frame in the game’s presenting OpenGL context. The launcher samples up to one frame per second and reads timer results asynchronously where the driver supports them. The thermal indicator shows the macOS thermal state.

**Skip startup videos** is on by default. Clear the checkbox in the launcher to play the opening videos.

## Gamepads

Connect your gamepad over USB or Bluetooth. The launcher can use the macOS **Game Controller** extended profile for one modern gamepad at a time. This path provides sticks, buttons, D-pad and triggers where the controller exposes them. Press **Menu**, **Start** or **Options**, depending on the controller, at the title screen. For Xbox and 8BitDo controllers, check the supported models and connection modes. [Apple's Xbox compatibility list](https://support.apple.com/en-us/111101) · [8BitDo's Apple compatibility list](https://www.8bitdo.com/apple/)

### Google Stadia Controller

The launcher routes the game's two vibration channels to the Stadia Controller over USB and Bluetooth. Bluetooth requires the controller's Bluetooth mode. [Google's pairing instructions](https://support.google.com/stadia/answer/13067284?hl=en)

### DualSense

Connect a DualSense to your Mac over USB or Bluetooth before clicking **Play**. Press **Options** at the title screen. The launcher registers a controller profile for your installed game and routes the game's two vibration channels to the DualSense handle actuators. The Bluetooth input bridge handles one DualSense at a time.

Select **Enable Adaptive Triggers** in the launcher for progressive resistance on DualSense L2, with brief releases when the front wheels show signs of locking under hard braking. R2 pulses briefly when shifting between forward gears and becomes firmer as the engine takes damage. This option uses the default D-Box setting in `hardware_settings_config.xml` and keeps the motion data inside the game process.

Set **Damage** to **Full** and **ABS** to **Off** in the game to make these effects easier to feel. Hover over the launcher checkbox for a description of both triggers.

During a terminal-damage slow-motion sequence, the handle actuators sustain a vibration that fades from the initial impact. It follows the game's vibration setting, including **Off**.

Open **DualSense Settings** to choose the DiRT 3 or Forza-style response independently for brake resistance, brake lockup and gear changes. **DiRT 3 Defaults** restores the feedback from v0.5.2 and keeps your saved **Enable Adaptive Triggers** choice. **Forza-style Preset** selects the alternative responses and lights. Turn on **Enable Adaptive Triggers** before playing to use the trigger effects. Changes apply on the next launch.

**Test Triggers** previews each selected response on a connected DualSense without opening the game. With multiple controllers connected, select the trigger output by device and transport. The preview uses a simulated pedal and gear sequence. **Copy Profile** and **Paste Profile** share the effect settings without including the device or telemetry destination.

The extra effects include a mid-travel brake stop, handbrake boost, a light throttle curve, idle and wheelspin pulses, and shift and lockup LEDs. The shift point uses the game's RPM ceiling when the installed build supplies a matching serializer. Wheelspin is estimated from wheel speeds. **Game vibration + audio** adds a vibration based on the game's stereo audio level between the game's own effects. **Forward telemetry to** optionally sends the original 152-byte DiRT 3 motion packets to an IPv4 or IPv6 address and UDP port.

## Troubleshooting

After a Steam game-language change, DiRT 3 may ask you to quit and relaunch once. Click **Quit**, then press **Play** in DiRT 3 Launcher again to use the saved language.

If the launcher reports that no compatibility profile matched, check the build of your Mac copy. Profile selection checks the instructions the runtime needs to patch. Executables with different SHA-256 hashes can use the same profile when those instructions match.

If you hear music and engine sounds but no narrator or co-driver, update to **v0.8.1** or later and relaunch the game. You can keep your current profile. Version 1.0.0 keeps the [voice playback fix](findings.md#narrator-and-co-driver-speech) and preserves the thread’s error value across synchronous callbacks.

**Show Logs** reveals the latest launcher session log in Finder, even after reopening the launcher. When [reporting an issue](https://github.com/PipeKnight/dirt3-apple-silicon-launcher/issues), include your Mac model, macOS version, game edition and build number. Share relevant log lines after removing account identifiers and personal paths.

To inspect a local game bundle from this repository, use Python 3 and the Xcode command-line tools.

```sh
python3 probe.py inspect --app "/path/to/DiRT 3 Complete Edition.app"
```

## Run the built-in benchmark

With the launcher installed in **Applications**, run this from the repository in a logged-in macOS session. The command uses Python 3 and the Xcode command-line tools. Keep Steam open when benchmarking the Steam edition.

```sh
runtime="/Applications/DiRT 3 Launcher.app/Contents/Helpers/Mac32.app/Contents/MacOS/mac32"
python3 probe.py run --engine "$runtime" --benchmark --timeout 300
```

The command uses the standalone copy in `/Applications` if present, then checks the default Steam library. Pass `--app "/path/to/DiRT 3 Complete Edition.app"` to choose a specific copy. The benchmark runs Aspen with eight cars and writes an XML report under `~/Library/Application Support/Feral Interactive/DiRT 3 Complete Edition/benchmarks/`. Use the graphics settings recorded in that file when comparing FPS. [Benchmark results](findings.md#frame-pacing-in-the-aspen-benchmark)

See the [performance plan](PERFORMANCE.md) for the Apple M4 results and the tests planned for frame pacing, thread scheduling and alternate renderers.

## Build a launcher for another game

Follow the [porting guide](PORTING-GUIDE.md) from the first mac32 launch through ABI debugging, support for multiple game builds, play testing and packaging.

## Build from source

Run these commands from the repository root on an Apple silicon Mac with Xcode's command-line tools installed. The release was built with the macOS 26.2 SDK and a macOS 15 deployment target. The temporary build path keeps spaces out of the paths passed to the guest compiler.

```sh
build_dir="$(mktemp -d /tmp/dirt3-runtime.XXXXXX)"
runtime="$build_dir/mac32"
llvm="$build_dir/llvm-project"

git clone https://github.com/Shagulka/mac32.git "$runtime"
git -C "$runtime" checkout --detach dcfed5b9ad1ca1356bddd39ac6a26e564d536c28
while IFS= read -r patch; do
  git -C "$runtime" apply "$PWD/patches/$patch" || exit 1
done < patches/series
LLVM="$llvm" "$runtime/tools/get-llvm.sh"

sdk="$(xcrun --sdk macosx --show-sdk-path)"
MACOSX_DEPLOYMENT_TARGET=15.0 make -C "$runtime" -j6 \
  CC="/usr/bin/clang -isysroot $sdk" mac32
LLVM="$llvm" make -C "$runtime" -j6 app
launcher/package.sh "$runtime" "$llvm"
```

The packaging script creates the app, standalone DMG, RecompLauncher ZIP, corresponding source archive and `SHA256SUMS` under `local/`. The ZIP contains the signed app and `recomplauncher.json` at its root. The source archive includes the patched mac32 tree, the LLVM sources used by the guest libraries and the launcher source under `project/launcher/`.

To rebuild offline from `DiRT-3-Launcher-source.tar.gz`, extract it to a path without spaces. From `DiRT-3-Launcher-source/`, run the following commands. The included mac32 sources already have all patches applied.

```sh
export LLVM="$PWD/llvm-project"
export MACOSX_DEPLOYMENT_TARGET=15.0
make -C mac32 -j6 CC="/usr/bin/clang -isysroot $(xcrun --show-sdk-path)" mac32
make -C mac32 -j6 app
bash project/tests/runtime.sh "$PWD/mac32"
bash project/launcher/package.sh --app-only "$PWD/mac32" "$LLVM"
```

<details>
<summary>Run the runtime tests</summary>

Run the tests from a logged-in macOS session so the OpenGL fixture can create a graphics context.

The DualSense fixture replays synthetic motion data and checks mixed trigger modes, stale data and USB/Bluetooth report encoding. The i386 tests run with both optimizations enabled, then with each fallback and both fallbacks together. No game or controller is required.

```sh
bash tests/runtime.sh "$runtime"
```

</details>

## What's next

I’ll soon be looking at more classic Codemasters games that Feral Interactive brought to the Mac. Stay tuned!

## License

The launcher and compatibility changes are available under GPL-3.0-or-later. The release includes license notices for mac32 and its bundled dependencies. [Project license](LICENSE)
