# DanmakuAlpha —— 给 iBox 加"弹幕透明度"调节

给 `com.super.tvbox`（iBox 2.5.1，可执行文件 `Player`）注入一个 dylib，
在不改原包任何逻辑的前提下，给弹幕加一个**可拖动、可记忆的透明度滑杆**。

不需要 App 源码，不需要 Mac（编译走 GitHub Actions 的 macOS runner）。

---

## 原理（为什么这样能行）

| 事实 | 出处 |
|---|---|
| 弹幕全部画在 `XBarrageRenderer.framework` 的 `BarrageCanvas` 里 | `-[BarrageCanvas init]`、`-[BarrageCanvas didMoveToSuperview]` |
| 这一层是独立 UIView，`alpha` 就是整层不透明度 | `-[BarrageRenderer view]` / `-[BarrageRenderer setView:]` |
| 包内**没有**任何透明度设置 | 7822 条中文字符串里 `透明` 出现 0 次 |

所以：`canvas.alpha = 0.4` 就等于"弹幕整体 40% 不透明"，不用碰渲染、不用碰 sprite。

实现上**不 hook 任何私有类**（注入时机和类加载顺序不可控，hook 容易崩），
改为前台每 0.6s 扫一次视图树找 `BarrageCanvas`，把 alpha 纠正成保存的值 ——
几十微秒的代价，换来不会被 App 内部实现变化搞崩。
如果 `canvas.alpha` 已经是 0（App 自己在"关闭弹幕"），脚本**不抢**，尊重开关。

## 交互

- 播放时屏幕右上方出现一个半透明「弹」字圆钮（**可拖动**，位置会记住）
- 点它 → 弹出面板：0.1~1.0 的滑杆 + `100% / 60% / 30%` 三个快捷档
- 拖动即时生效，退出 App 再进仍然保留
- 不在播放页时不显示按钮（检测不到 canvas 就不显示）

## 构建（GitHub Actions）

1. 新建一个仓库，把**本文件夹的全部内容**放到仓库根目录（`Makefile`、`control`、
   `Tweak.x`、`.github/` 都要在根）。
2. push 到 `main` 分支，或手动 `Actions → build-danmaku-alpha → Run workflow`。
3. 跑完在 `Artifacts` 下载 **`DanmakuAlpha-dylib`**，里面有 `DanmakuAlpha.dylib`。

> 首次构建约 2~4 分钟。`macos-14` runner 自带 Xcode，Theos 现场 clone。

## 注入 + 签名（eSign）

1. eSign 里导入原包 `iBox_v2.5.1.ipa`。
2. 选择 **注入 dylib / 注入插件**，选中 `DanmakuAlpha.dylib`。
   （若你的 eSign 版本没有这个入口：解压 ipa → 把 dylib 拷进
   `Payload/Player.app/` → 在 `Player` 的 `LC_LOAD_DYLIB` 里加
   `@executable_path/DanmakuAlpha.dylib` → 重新打包。eSign 的注入功能做的就是这件事。）
3. 用你的企业证书签名、安装。
4. **不要改 bundle id**，必须保持 `com.super.tvbox`
   （AliyunPlayer 的 `AlivcLicenseKey` 和 `BGTaskSchedulerPermittedIdentifiers` 都绑死它）。

## 排错

| 现象 | 原因 / 处理 |
|---|---|
| 装了没按钮 | 只在实际播放页出现。若一直不出现，说明 canvas 类名不是 `BarrageCanvas`，告诉我，我把 `collectCanvasIn:` 的判断放宽 |
| 按钮挡住了原 UI | 直接拖到角落，位置会存下来 |
| 弹幕没变淡 | 说明 App 是用 `canvas` 的**父层** alpha 控制显示；把判断改成取 `canvas.superview` 即可，告诉我我来改 |
| 想默认更淡 | 改 `Tweak.x` 里 `kMaxAlpha`，或者装上后滑到 30% 就记住了 |
| 想加"弹幕速度/字号" | 同样思路，`BarrageRenderer` 上有 `speed` 属性可挂；需要的话说 |

## 文件

```
Makefile                     Theos 构建脚本（ARCHS=arm64，对应原包单架构）
control                      deb 描述（仅本地调试用，注入不需要）
Tweak.x                      全部逻辑（单文件，约 380 行）
.github/workflows/build.yml  macOS 云编译 + 产物上传
```

## 边界

这是纯播放器体验功能。不涉及去广告、VIP、解析接口、片源 —— 那些不做。
