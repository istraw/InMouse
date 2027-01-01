# InMouse 发布与应用内更新

InMouse 使用独立的 Sparkle Ed25519 更新签名、公钥及 `com.istraw.inmouse` Release Bundle ID。旧手势 JSON 仍位于 `~/Library/Application Support/StrokeMouse/gestures.json`，首次启动正式版会导入先前开发版的偏好设置。首次安装正式版需要重新授权辅助功能。

## 更新来源

“检查更新”通过 Sparkle 获取与运行架构对应的更新列表：

- `https://github.com/istraw/InMouse/releases/latest/download/appcast-arm64.xml`
- `https://github.com/istraw/InMouse/releases/latest/download/appcast-x86_64.xml`

0.0.41 的旧版本仍是手动更新入口，需先手动安装 0.1.0；后续构建可以检查、下载并安装更新，是否有更新以内部 build 为准，同一展示版本也可以更新到更高的 build。

更新签名私钥保存在本机登录钥匙串中，Sparkle account 为 `inmouse-istraw`。项目只保存公钥，禁止提交或上传私钥到公开仓库。未来发布须使用同一密钥，换电脑前可用 Sparkle 的 `generate_keys --account inmouse-istraw -x <安全文件>` 导出并妥善备份。

## 本机构建

在 `project.yml` 更新 `MARKETING_VERSION` 与 `CURRENT_PROJECT_VERSION` 后生成工程。Build 独立于展示版本，必须高于所有已发布构建号。当前版本为 **0.1.4（1034）**。日常修改默认不自动发版，待用户明确要求后再统一发布。

```bash
./scripts/generate_project.sh
# SPARKLE_PUBLIC_KEY 使用 project.yml 中的公钥；签名证书选本机可用身份。
SPARKLE_PUBLIC_KEY='<项目公钥>' CODE_SIGN_IDENTITY='<签名证书>' ARCH=arm64 ./scripts/package-app.sh
SPARKLE_PUBLIC_KEY='<项目公钥>' CODE_SIGN_IDENTITY='<签名证书>' ARCH=x86_64 ./scripts/package-app.sh
./scripts/generate-personal-appcasts.sh
```

安装包使用当前本机 SDK 时，通过 `EXPECTED_MACOS_SDK_MAJOR` 指定主版本；支持的最低系统仍为 macOS 14。

发布到同一 GitHub Release：两个架构的 ZIP、DMG、TAR.GZ，以及 `appcast-arm64.xml`、`appcast-x86_64.xml`、`SHA256SUMS.txt`。先上传全部资产到草稿，检查完成后再发布，避免用户读到不完整的更新源。必须是正式发布（非 prerelease），GitHub 的 `/latest/` 链接才会指向它。

## Apple 签名状态

当前发布使用本机 Apple Development 证书签名，并使用独立 Ed25519 密钥签署更新档案；未进行 Apple 公证。首次从网络下载时，macOS 可能阻止启动，需要按 [README_zh-Hans.md](../README_zh-Hans.md) 中“首次启动：开启‘任何来源’”一节，根据系统版本开启“任何来源”或单独放行 InMouse。这与 Sparkle 更新包签名是两回事，不能宣称该包已通过 Developer ID 公证。

若需要常规对外分发体验，后续须配置 Developer ID Application 证书与公证凭据，并保留现有 Sparkle 密钥。现有 GitHub Actions Release 工作流改为手动触发，仅在对应发布证书／公证 secrets 配好后使用；本地发布不导出 Apple 证书私钥到 GitHub。

## 0.1.4（build 1034）

- 全面优化设置、手势编辑器、首次引导与状态栏界面的视觉和交互。
- 新增 Magic Mouse 手势：二至四指轻点／轻点两下／点按／点按两下／四向滑动，以及双指捏合、张开和左右 TipTap，共 28 种。
- 新增轨迹颜色模式（固定颜色或实时匹配结果）、手势完成后指针归位，以及触控板绘制停顿后自动执行（150–800 毫秒）。
- macOS 原生多窗口排列不可用时，只把目标窗口移到所选半屏，不移动其他窗口。
- 访达动作新增「打开指定文件夹…」，内置动作支持按操作分类筛选。
- 含 Magic Mouse 手势的备份与导出使用配置格式 v11，旧版 InMouse 无法读取。

## 0.1.3（build 1028）

- 改善 EX Mini 等应用中的右键短按回放，减少画板菜单无法弹出的情况。
- 鼠标指针下的窗口优先按窗口编号匹配，避免辅助功能返回旧坐标时定位失败。
- 轨迹使用设置中的线宽和透明度，移除额外光晕，起点填充和描边可以分别设置颜色与透明度，也可关闭描边。
- 进入同步页时自动加载远端历史，备份成功后刷新列表，支持在独立窗口预览并确认恢复。自动加载历史不会开启自动备份或覆盖本机配置。

## 0.1.0 整合版：状态栏模式

升级后首次启动会启用“隐藏 Dock 图标”，保持状态栏入口可见，并选用新的鼠标＋环绕轨迹单色模板图标。打开设置时 Dock 图标临时显示，关闭设置后自动隐藏，应用与手势继续运行；从状态栏菜单可以重新打开设置或退出。之后可在通用设置自行调整，后续启动不会反复覆盖选择。

## 0.1.1 同版本更新（build 1015）

- 最大化优先调用 macOS 原生“填充”，恢复时优先调用“恢复上一个大小”，并等待动画和窗口结果稳定，避免分步跳动及恢复到中间位置。
- 新增上下左右半屏及四角布局，共 8 种；新增系统双窗口、三窗口、四窗口排列，共 9 种。
- 窗口动作先选分类，再选具体操作，分为基础操作、单窗口布局、多窗口排列、尺寸与屏幕、应用窗口与切换。
- 多窗口排列要求 macOS 15 及以上、前台聚焦窗口，会同时调整其他窗口，恢复只还原手势目标窗口。
- 包含新布局动作的配置使用 v10，原有配置无需迁移；旧版应用无法读取新动作，请保留备份。

## 0.1.1 首次发布（build 1011）

- Xcode 工程、应用 Target 与 Scheme 统一为 InMouse。
- 恢复默认手势前增加覆盖范围与不可撤销的确认提示。
- 调整同步页面操作顺序，补充按钮不可用原因，精简重复的连接信息和操作。
- 合入上游微信窗口捕获与多指快速轻点识别修复。
- 本地构建与打包暂存目录使用 `.noindex`，减少系统应用搜索中的重复入口。
