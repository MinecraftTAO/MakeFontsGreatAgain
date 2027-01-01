[简体中文](README.md) | **`English`**

<img src="https://raw.githubusercontent.com/MinecraftTAO/MakeFontsGreatAgain/custom/banner.png" alt="MFGA LXGW WenKai Mono Nerd" width="100%"/>

# MFGA LXGW WenKai Mono Nerd

**Make Fonts Great Again ! — Custom LXGW WenKai Mono Nerd Edition**

> The `custom` branch of this repository is a customized fork of [Numbersf/MakeFontsGreatAgain](https://github.com/Numbersf/MakeFontsGreatAgain), bundling **LXGW WenKai Mono Nerd / LXGW ZhenKai** as the primary fonts along with read-only tmpfs Font Guard, smart Latin font hijacking, Android 17 (PixelOS 17) compatibility fixes, and automated local/CI packaging.

[![Upstream Telegram](https://img.shields.io/badge/Upstream-Telegram-blue.svg?logo=telegram)](https://t.me/AndroidCoreLayer)
[![Upstream Coolapk](https://img.shields.io/badge/Upstream-Coolapk-3DDC84?style=flat-square&logo=android&logoColor=white)](http://www.coolapk.com/u/28259173)

---

> [!TIP]
> Retaining upstream MFGA's full Unicode fallback and emoji stack ([font sources and licenses](./LICENSES.md)), this module provides complete glyph coverage of `Unicode Latest` (including Private Use Areas), with `ZUno-Number.ttf` displaying code points for `Reserved` and unassigned PUA characters.
>
> Regular users can jump to [Custom Fork Highlights](#fork-changes) and [Quick Start](#quickstart).
> To learn more about how it works, see [Core Mechanisms](#core) and [Building](#build).

<a id="fork-changes"></a>

## 🎯 Custom Fork Highlights

- **LXGW WenKai Mono Nerd Primary Fonts (`mfga_lxgw_wenkai_mono_nerd`)**: `200.ttf`, `300.ttf`, and `400.ttf` use `LXGWWenKaiMono Nerd Font` (Light / Regular / Medium); `700.ttf` mixes bold `LXGWWenKaiMono` Latin glyphs with `LXGW ZhenKai`; includes matching Latin/italic/monospace masters (`Roboto-Regular.ttf`, `Roboto-Italic.ttf`, `DroidSansMono.ttf`, etc.).
- **Non-destructive Font Guard**: Mounts empty read-only `tmpfs` overlays onto `/data/fonts/config` and `/data/fonts/files` during `post-fs-data` (with `sepolicy.rule` and `system_server` mount-namespace verification), blocking GMS font pushes without erasing underlying files while staying fully synced with the WebUI toggle and uninstall restore flow.
- **Smart Latin Font Hijacking & Android 17 Fixes**: Automatically replaces system `Roboto*`, `GoogleSans*`, `ProductSans*`, `Sys*`, `Inter*`, and `DroidSans*` across `/system`, `/product`, and `/system_ext` at install time (replacing Latin faces together within OEM families except groups linked to lockscreen `*Clock*` fonts, normalizing partition paths and SELinux contexts for KernelSU OverlayFS, and restoring the Android 17 `roboto` family alias).
- **Before upgrading**: Disable or uninstall the old or conflicting font module in your root manager, reboot once, then flash this version. Marking a module disabled or removed does not immediately unmount it. After the check, the installer handles the legacy `MFGA_wenkai_mono_nerd` ID and any remaining GMS toggle state.

<a id="features"></a>

## ✨ Features

<table>
<tr>
<td width="50%" align="left" valign="top">
<a href="#coverage"><b>🔤 Full Glyph Coverage</b></a><br>
<sub>Full coverage of the latest Unicode, plus some influential (Supplementary) Private Use Area symbols</sub>
</td>
<td width="50%" align="left" valign="top">
<a href="#gms"><b>🌐 Block GMS Fonts</b></a><br>
<sub>One-tap via action.sh / WebUI; safely overrides most GAPPS</sub>
</td>
</tr>
<tr>
<td align="left" valign="top">
<a href="#range"><b>✂️ Block Font Ranges</b></a><br>
<sub>Specify Unicode ranges of a ttf / otf to block; the rest of the font stays in effect</sub>
</td>
<td align="left" valign="top">
<a href="#color"><b>🎨 Change Symbol Colors</b></a><br>
<sub>Colorize the main font directly in the WebUI (COLRv0)</sub>
</td>
</tr>
<tr>
<td align="left" valign="top">
<a href="#xml"><b>🧩 Automatic Font Config Detection</b></a><br>
<sub>Automatically searches for *font*.xml; supports whitelist / blacklist and reverting</sub>
</td>
<td align="left" valign="top">
<a href="#workbench"><b>☰ Font Workbench</b></a><br>
<sub>Continuous 100–900 adjustment; real-time global system font weight tuning</sub>
</td>
</tr>
<tr>
<td align="left" valign="top">
<a href="#xposed"><b>🪝 Xposed Fallback</b></a><br>
<sub>Covers some apps that declare font files under res/font</sub>
</td>
<td></td>
</tr>
</table>


<a id="quickstart"></a>

## 🚀 Quick Start

### 1. Theoretical Compatibility

| System | Minimum Supported Version | Best-Fit Range |
|:---|:---:|:---:|
| ColorOS / OxygenOS | Android 9+ | Android 13+ |
| HyperOS / MIUI | Android 11+ | Android 13+ |
| One UI / ZUI / MagicOS / OriginOS / Flyme AIOS | Android 9+ | Android 10+ |
| AOSP / AOSP-like systems | Android 9+ | Android 10+ |

### 2. Installation

```text
Install this module
→ Reboot
→ In your root manager, tap "Action" (action.sh) or open the WebUI
→ Block GMS fonts / block ranges / colorize as needed
```

<a id="core"></a>

## 🧩 Core Mechanisms

### 1. Full Glyph Coverage <a id="coverage"></a>

Multiple fonts are combined to completely cover all characters defined in `Unicode Latest`.

```text
Defined characters             → Glyph shown by the corresponding font
Reserved symbols               → ZUno-Number.ttf shows their Unicode code point
Unassigned Private Use symbols → ZUno-Number.ttf shows their Unicode code point, with an extra black box at the bottom right to tell them apart
```

### 2. Block GMS Fonts <a id="gms"></a>

Run it via `action.sh` or the `WebUI`. No reboot is needed, and it covers most GAPPS. The `WebUI` version works around cases where the volume keys don't respond.

Notes:

| Item | Requirement |
|---|---|
| PlayIntegrityFix module | [Android 15 and below] **Can cause some Google UIs to crash** (also related to the mount method to some extent) |
| Unmount module | [Android 14 and below] Enable it **separately** for Play Services and the Play Store |
| Default unmount module | **Do not** enable |
| Shamiko whitelist | **Do not** enable |

Since 17.1.1: faster execution, a new restore switch, and re-execution on reboot are added, and the WebUI remembers the blocking state. The app crash issue is fully resolved.

### 3. Block Font Ranges <a id="range"></a>

Specify the Unicode ranges of a `ttf / otf` to block; the parts outside those ranges remain in effect. See the table below for usage.

| Mode | Input | Example | Takes Effect |
|---|---|---|---|
| Entire font | A single font file name | `BraillePatterns.ttf` | After tapping Block / Restore and rebooting |
| Single range | File name + English comma + English parentheses (Unicode code points inside the parentheses) | `BraillePatterns.ttf,(U+2800-U+28FF)` | Immediately; fallback fonts require a reboot |
| Multiple ranges | Same as above, with ranges separated by English semicolons | `Private-UseTest.ttf,(U+F002B-U+F003B;U+F0038-U+F003F)` | Same as above |

> [!NOTE]
> The comma, parentheses, and semicolons must be **English (half-width)** characters. Blocking the main font is prohibited, and the font being blocked must be located in the module's path.

### 4. Symbol Colorization <a id="color"></a>

The WebUI lets you change the color of any symbol directly. Colorizing the main font requires system support for COLRv0, i.e. Android 10 or above.
```text
U+XXXX;#RRGGBB
```
Assign a fixed color to the glyph of a specified Unicode character. The change is applied to all nine font weights: 100.ttf through 900.ttf. Running the exact same command again (same Unicode code point + same color) will restore the glyph to its default color. If the Unicode code point is the same but a different color is specified, the existing color will be replaced directly with the new one without requiring restoration first.
> This is also why the best-fit version is Android 10 rather than the lower Android 9.

### 5. Automatic Font Config Detection <a id="xml"></a>

`search_dirs.sh` replaces existing configs only. Legacy `fonts.xml` forbids `supportedAxes`. Android 15+ `font_fallback.xml` is installed by name. Unless a dedicated modern source exists, the build copies the static legacy config, so identical hashes are expected. Before packaging, `tools/check_fonts.py` checks primary files and `fvar` axes of bundled fonts. ROM-specific fallbacks remain device-provided.

For standard templates, SFNT and `fvar` checks group faces by family and `fallbackFor`. A `wght` Regular paired with static Bold supplies both 400/700; all-static pairs are unchanged. Unmatched mixed groups retain one consistent axis set. See `font-families.log` in the module directory. Reinstall after ROM font updates.

`script/search_dirs.sh` handles only the two standard configs above and four OEM configs: `fonts_base.xml`, `fonts_ule.xml`, `flyme_font_fallback.xml`, `flyme_fallback.xml`. For OEM configs it inserts the module family once before the first recognized primary `zh-Hans` family, preserving the original fallback chain. Unsupported structures are skipped and logged. `fonts_customization.xml` and unknown configs are never replaced.

### 6. Font Workbench <a id="workbench"></a>

Adjust the Android system font weight in real time without modifying or replacing font files.

Adjusts the global font weight via the Android "Secure Settings" interface, offering continuous 100–900 adjustment with live preview.

The font weight is adjusted by executing the following system command:
```text
settings put secure font_weight_adjustment <value>
```

The Workbench maps UI weight values to the Android system font weight adjustment offset, where "400" corresponds to the neutral adjustment value "0".

The Android Framework recalculates the font weight based on this adjustment value rather than directly modifying font files or replacing font glyphs.

Scope and limitations:

- Supported on Android 12 and above only.
- Requires permission to execute Secure Settings modification commands.
- Actual results depend on the system Framework, font configuration, and each app's own font implementation.
- Not all apps are guaranteed to respond to weight changes; some apps may need to be restarted to update.
- Does not modify the original TTF/OTF font files, nor does it change the weight range supported by the fonts themselves.

### 7. Xposed Fallback <a id="xposed"></a>

Since 17.0.1, an Xposed edition of MFGA is available, covering apps that go through the conventional font declaration path. <br>
In theory, any app whose res/font directory contains a font-family declaration file (such as inter.xml) can be handled by this module. <br>
Since there are so many such apps, if you run into an app that isn't covered, you need to add it to the Xposed scope yourself and test the result.

### 0. Multilingual Support / Help Translate

The module automatically reads the system language (`persist.sys.locale`), and the output of `action.sh`, `customize.sh`, `service.sh`, etc. is shown in the matching language. Currently Chinese, English, Japanese, and Russian are included.

> To translate MFGA into your language, or to improve an existing translation, please submit a PR manually.



## 🏁 Major Version History

| Version | Content |
|---|---|
| `14.9.6` | First GMS font blocking |
| `15.5.1` | Full Unicode 16 coverage |
| `15.8.2` | Full Unicode 17 coverage |
| `15.9.0` | More visual customization |
| `16.0.1` | New approach to resolve some conflicts between the additional emoji font and the main emoji font |
| `16.1.0` | Translations cover all scenarios |
| `16.1.1` | Automatic detection of `*font*.xml` |
| `16.2.1` | Allows blocking font ranges while keeping the parts outside the range |
| `17.0.0` | WebUI colorization of main-font symbols |
| `17.1.1` | GMSF blocking fully reworked |

<a id="customize"></a>

## 🛠️ Customization

The module lets you replace the **main font** yourself. The main font handles English letters, digits, and basic symbols.

### Steps

- Prepare your own font files in `.ttf` format
- Name the files following the module's naming rule, using round hundreds from 100 to 900 for the weight [for example 400 / 500 / 700]
- Put them into the module directory, overwriting or replacing the original main font
- To change standard font mappings, edit `fonts.xml` and any dedicated `font_fallback.xml` before building. See [Automatic Font Config Detection](#xml).
- Reboot to apply

### Notes

- The main font also contains some combining symbols and Private Use Area symbols, which may override the display of other additional fonts
- Some systems or apps still use the system font; you need to enable Roboto in the system settings for it to take effect (e.g. ColorOS Notes)
- It is recommended to use the **MFGA-SELFUSE** edition as the baseline

<a id="build"></a>

## 📦 Building (Local & CI)

- **Local build**: Install `python3 -m pip install fonttools`, then run `bash tools/build_module.sh`. It uses cached primary fonts from `custom_fonts/` (downloading any missing ones from the `font-assets` pre-release), fetches the latest upstream `MFGA-*.zip` base (or accepts `UPSTREAM_ZIP=/path/to/MFGA.zip`), and outputs `dist/mfga_lxgw_wenkai_mono_nerd-<version>.zip`.
- **GitHub Actions release**: Push a `v*` tag or run the `Build and Release Module` workflow manually to build the zip, publish the GitHub Release, and automatically update `update.json` and `module.prop` on the `custom` branch.

## Credits

- [MakeFontsGreatAgain](https://github.com/Numbersf/MakeFontsGreatAgain) (Numbersf / 咿云冷雨): Upstream MFGA module architecture, Unicode fallback stack, WebUI, and Xposed fallback.
- [LxgwWenKai](https://github.com/lxgw/LxgwWenKai) & [LxgwZhenKai](https://github.com/lxgw/LxgwZhenKai) (lxgw / 落霞孤鹜): Open-source LXGW WenKai and LXGW ZhenKai fonts.
- [LxgwWenKaiNerdFont](https://github.com/Yikai-Liao/LxgwWenKaiNerdFont) (Yikai-Liao): Nerd Font patched LXGW WenKai builds.
- [killgmsfont](https://github.com/MrCarb0n/killgmsfont): The inspiration for GMSFD.
- [Unicodia](https://github.com/Mercury13/unicodia/tree/main/Fonts): A powerful Unicode encyclopedia.
- [Plangothic_Project](https://github.com/Fitzgerald-Porthmouth-Koenigsegg/Plangothic_Project): Supplies glyphs for the CJK Unified Ideographs extension blocks.
- [Warcraft-Font-Merger](https://github.com/nowar-fonts/Warcraft-Font-Merger): The NotoSansPro toolchain.

<a id="changelog"></a>

## 📝 Changelog

> For the full history, see the [full changelog](./docs/CHANGELOG-EN.md). Only recent highlights are kept here.

### 17.1.2.12-18-alpha2(1717180006)

| Category | Content |
|---|---|
| Fonts | Synced fonts |
| WebUI | Added primary font weight customization requires Android 12+ |
| GMSFD | Optimized post-reboot blocking status detection logic |

### 17.1.1.12-09-alpha (1717180005)

| Category | Content |
|---|---|
| Glyphs | Full support for Unicode 18 color emoji |
| GMSFD | Faster execution; new restore switch; re-execution on reboot |
| Fixes | Fixed app crashes that could occur when blocking GMS (a small chance remains) |
| WebUI | The GMS blocking state switch is now remembered |

### 17.0.1.08-31-alpha2 (1717180003)

| Category | Content |
|---|---|
| Compatibility | HyperOS 4 |
| Fonts | Synced / added some fonts; adjusted the colors of some Private Use Area symbols |
| New | Xposed edition of MFGA, covering some apps that bundle their own fonts |
| Emoji | Initial support for some Unicode 18 color emoji (early preview) |

```text
🛙🪋🪌🪍🫌🫝🫫🫹🫺
```
