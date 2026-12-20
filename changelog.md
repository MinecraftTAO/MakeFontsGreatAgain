## 简体中文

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
