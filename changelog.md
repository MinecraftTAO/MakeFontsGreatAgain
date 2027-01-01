## 简体中文

### v1.2.0 (versionCode: 8)
- 1. **升级前请先在 Root 管理器中禁用或卸载旧版及同类字体模块，重启一次后再刷入。** 安装器检测到旧字重文件仍在挂载时会中止，避免误判原厂字体和配置
- 2. ColorOS、Flyme 仅在可识别的主 `zh-Hans` 族前插入中文多字重，保留原厂回退链和厂商节点。跳过未知 XML，移除旧版黑白名单配置，详情见 `font-families.log`
- 3. GoogleSansFlex、RobotoFlex、InterVariable 等单字面可变字体按需替换为轻量静态西文母本，保留 Roboto 斜体。仅对不小于 2 MiB 的 `Sys*` 使用中文母本；跳过 TTC、非零索引、异常字体及锁屏时钟关联族
- 4. Font Guard 挂载失败时不再清空 `/data/fonts`，减少开机 GMS 屏蔽重试及复检。扩充 Android 14/16 模拟安装测试
- 5. **兼容性提示**：中文和补字仍依赖模块挂载，应用看不到模块字体时仍可能缺字或闪退

### v1.1.3 (versionCode: 7)
- 1. 针对 Android 16 上 Gemini 对话及 GMS UI 的 `libminikin.so` 崩溃，安装时按字体族及 `fallbackFor` 检查真实 `fvar` 轴。Noto 可变 Regular 与静态 Bold 混用时，改用同一可变字体提供 400/700，纯静态组合保持不变
- 2. 恢复 GoogleSans、GoogleSansFlex 和 InterVariable 等西文与数字替换，按 ROM 定制族统一处理常规和斜体成员，保留锁屏时钟关联族
- 3. 新增 `font-families.log` 安装日志与 Android 14/16 模拟安装回归测试。更新 ROM 字体后请重装模块；Gemini 真机复测待确认

### v1.1.2 (versionCode: 6)
- 1. 针对 Android 16 上 Gemini / GMS UI 的 `libminikin.so` 崩溃风险，移除静态 Roboto / RobotoFlex 的无效可变轴声明，改用静态字重与斜体映射；真机复测待确认
- 2. 修正默认回退、衬线及中日韩字体族的缺失字重引用，统一映射至 `200.ttf` / `300.ttf` / `400.ttf` / `700.ttf`，清理失效的 ZDigit 和旧版 Emoji 引用
- 3. 安装时保留 ROM 定制配置中声明可变轴的整族字体，继续替换普通静态 Google 字体；部分 Google 界面会保留原生西文字形
- 4. 分开安装 `fonts.xml` 与 `font_fallback.xml`，本地及 GitHub Actions 打包前检查主字体文件和 `fvar` 轴

### v1.1.1 (versionCode: 5)
- 1. `fonts.xml` 将 `monospace` 族由旧版 `DroidSansMono.ttf`（125KB 臻楷西文子集）切换为主字体 `200.ttf` / `300.ttf` / `400.ttf` / `700.ttf`，默认等宽直接启用完整的霞鹜文楷等宽 + Nerd Fonts 3.5.1 并支持多字重（含原生粗体 `700.ttf`），统一中英风格与行高度量

### v1.1.0 (versionCode: 4)
- 1. `fonts.xml` 注册独立的 `LXGWWenKaiMono Nerd Font` 命名族及字重别名（300/400/500/700 精确对应 `postScriptName`），方便网页 CSS `font-family` / `local()` 及应用显式调用
- 2. 新增粗体场景下的 Nerd Font 私用区图标兜底（置于 Emoji 与常规补字之后、编码框之前），避免粗体 Nerd 图标漏到编码框
- 3. 替换全新设计的专属项目 Banner、WebUI 图标与 Xposed 模块图标
- 4. 配套 `MFGA Xposed` 升级至 v1.6：移除 `LegacyEntry` 硬编码 7 应用白名单，新增 `Typeface.create(String, int)` 拦截以接管 `google-sans*` 等定制命名族，并将 Play 商店加入推荐作用域

### v1.0.1 (versionCode: 3)
- 1. 修复 KernelSU `meta-overlayfs` 下 `customize.sh` 新生成文件（`/product/fonts/GoogleSans*` 等）残留 `adb_data_file` SELinux 标签的问题，安装末尾统一修正权限与 `u:object_r:system_file:s0`
- 2. 英文字体劫持新增匹配 `ProductSans*.ttf` 并输出跨分区劫持日志
- 3. `action.sh` 额外清理 `/data/user/*/com.google.android.gms/cache/fonts*` 缓存
- 4. 更新 `module.prop` 作者与描述、`LICENSES.md` 及中英文 `README`

### v1.0.0 (versionCode: 2)
- 1. 基于上游 MFGA `17.1.2.12-18-alpha2` 重构迁移，完整保留 WebUI 字体工作台、GMS 开关状态记忆与卸载自动恢复
- 2. 模块 ID 正式更名为 `mfga_lxgw_wenkai_mono_nerd`，自动标记清理旧版 `MFGA_wenkai_mono_nerd` 并迁移 GMS 开关状态
- 3. 集成 Font Guard 非破坏性只读 `tmpfs` 保护（支持动态读取目录属性与失败回退），修复清理 `/data/fonts` 时误删 `config`/`files` 目录的问题
- 4. 适配 Android 17（PixelOS 17）：补齐 `fonts.xml` 的 `roboto` 别名，跳过锁屏 `*Clock*` 字体，跨分区改用轻量西文母本独立副本，修复 Play 商店方块与闪退问题
- 5. 新增本地一键打包脚本 `tools/build_module.sh` 与 GitHub Actions 自动构建发版流程

---

## English

### v1.2.0 (versionCode: 8)
- 1. **Before upgrading, disable or uninstall the previous version and any conflicting font modules in your root manager, then reboot once before flashing.** Installation stops if old weight files are still visible, so they are not mistaken for ROM fonts
- 2. On ColorOS and Flyme, insert Chinese weights only before a recognized primary `zh-Hans` family, preserving OEM nodes and fallbacks. Skip unknown XML files and retire the old allow/block lists. See `font-families.log`
- 3. Replace eligible single-face variable fonts such as GoogleSansFlex, RobotoFlex and InterVariable with lightweight static Latin fonts while keeping Roboto italics. Only `Sys*` files of 2 MiB or larger use CJK replacements. Skip collections, nonzero indices, malformed fonts and lockscreen clock families
- 4. Preserve `/data/fonts` when Font Guard mounts fail and reduce GMS retries and rechecks at boot. Expanded simulated Android 14/16 installation tests
- 5. **Compatibility note**: Chinese and supplementary fonts still depend on module mounts. Apps that cannot see those fonts may still show missing glyphs or crash

### v1.1.3 (versionCode: 7)
- 1. Mitigated Android 16 `libminikin.so` crashes in Gemini conversations and GMS UI by checking actual `fvar` axes per family and `fallbackFor` at install time. Mixed Noto variable Regular and static Bold pairs now use one variable face at 400/700. All-static pairs remain unchanged
- 2. Restored Latin and digit replacement for GoogleSans, GoogleSansFlex and InterVariable. Regular and italic faces are handled together, excluding families linked to lockscreen clocks
- 3. Added `font-families.log` and simulated Android 14/16 installation tests. Reinstall after ROM font updates. On-device Gemini confirmation is pending

### v1.1.2 (versionCode: 6)
- 1. Removed invalid variation settings from static Roboto / RobotoFlex faces and used static weight and italic mappings to mitigate Android 16 `libminikin.so` crashes in Gemini and GMS UI. On-device confirmation is pending
- 2. Mapped missing weights in default, serif and CJK families to `200.ttf` / `300.ttf` / `400.ttf` / `700.ttf` and removed stale ZDigit and legacy Emoji references
- 3. Preserved entire families with axis declarations in ROM customization files. Ordinary static Google fonts are still replaced, but some Google screens may retain native Latin glyphs
- 4. Installed `fonts.xml` and `font_fallback.xml` separately and added primary font and `fvar` checks to local and GitHub Actions builds

### v1.1.1 (versionCode: 5)
- 1. Updated the `monospace` family in `fonts.xml` from legacy `DroidSansMono.ttf` (125KB ZhenKai Latin subset) to primary fonts `200.ttf` / `300.ttf` / `400.ttf` / `700.ttf`, enabling full LXGW WenKai Mono + Nerd Fonts 3.5.1 with multi-weight support (including native bold `700.ttf`) and unified Latin/CJK metrics out of the box

### v1.1.0 (versionCode: 4)
- 1. Registered standalone `LXGWWenKaiMono Nerd Font` named family and weight aliases (300/400/500/700 with exact `postScriptName`) in `fonts.xml` for reliable CSS `font-family` / `local()` matching
- 2. Added a Nerd Font PUA fallback for bold text after Emoji/supplementary fonts and before `ZUno-Number.ttf`
- 3. Replaced project Banner, WebUI icon, and Xposed launcher icons with custom artwork
- 4. Upgraded companion `MFGA Xposed` to v1.6: removed the hardcoded 7-app whitelist in `LegacyEntry`, hooked `Typeface.create(String, int)` for custom named families (`google-sans*`, etc.), and added Play Store to the default scope

### v1.0.1 (versionCode: 3)
- 1. Fixed SELinux context (`adb_data_file` → `u:object_r:system_file:s0`) on files newly created during `customize.sh` (such as `/product/fonts/GoogleSans*`) under KernelSU `meta-overlayfs`
- 2. Added `ProductSans*.ttf` matching and cross-partition hijack logging in `customize.sh`
- 3. Extended `action.sh` cleanup to also clear `/data/user/*/com.google.android.gms/cache/fonts*`
- 4. Updated `module.prop` metadata, `LICENSES.md`, and CN/EN `README` docs

### v1.0.0 (versionCode: 2)
- 1. Rebased onto upstream MFGA `17.1.2.12-18-alpha2`, retaining WebUI Font Workbench, stateful GMS toggle, and restore-on-uninstall
- 2. Renamed module ID to `mfga_lxgw_wenkai_mono_nerd` with automatic cleanup of legacy `MFGA_wenkai_mono_nerd` and state migration
- 3. Integrated non-destructive read-only `tmpfs` Font Guard with dynamic attribute detection and safe fallback; preserved `/data/fonts/{config,files}` directories during cleanup
- 4. Android 17 (PixelOS 17) compatibility: added `roboto` alias in `fonts.xml`, skipped `*Clock*` fonts, and used standalone Latin masters across partitions to resolve Play Store tofu/crash issues
- 5. Added local packaging script `tools/build_module.sh` and GitHub Actions automated release workflow

---

- Repository: https://github.com/MinecraftTAO/MakeFontsGreatAgain/tree/custom
- Upstream MFGA: https://github.com/Numbersf/MakeFontsGreatAgain (by 咿云冷雨@Numbersf)
- Primary Fonts: [LXGW WenKai](https://github.com/lxgw/LxgwWenKai) & [LXGW ZhenKai](https://github.com/lxgw/LxgwZhenKai) (by 落霞孤鹜lxgw), [LXGW WenKai Nerd Font](https://github.com/Yikai-Liao/LxgwWenKaiNerdFont) (by Yikai-Liao)
