# Sunn — Harekat 2 Online iOS 注入 dylib

`libh2cheat.dylib`：注入 `Payload/Harekat2.app/Harekat2` 的 `LC_LOAD_DYLIB`，
全能签重签后直接装。**全程不需要 Mac**（编译在 GitHub Actions `macos-latest`，注入在 Windows 用 LIEF）。

## 编译

- 进 **Actions** → `build-dylib` → **Run workflow**
- 跑完在页面底部 **Artifacts** 下载 `libh2cheat`

产物：`libh2cheat.dylib`（arm64 iOS，install_name = `@executable_path/Frameworks/libh2cheat.dylib`）

本地等价：
```bash
bash dylib/build.sh dylib/build
```

## 注入（Windows）

```powershell
$py = "C:\Users\Hu\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe"
& $py -m pip install lief

& $py tools\inject.py `
  "D:\SunnWS\caokong2\com.devlaps.harekat2_5.2.5_maclub.net.ipa" `
  "libh2cheat.dylib" `
  "D:\SunnWS\caokong2\Harekat2_5.2.5_mod.ipa" --strip-signature
```

## 安装

全能签 → 导入 `Harekat2_5.2.5_mod.ipa` → 选证书 → 签名安装。
**确认签名列表里包含 `Frameworks/libh2cheat.dylib`**，否则启动闪退。

## 原理

UnityFramework 导出了完整的 il2cpp C API，所以本 dylib 全部走 `dlsym` + `il2cpp_runtime_invoke`，
**不打 inline hook、不改机器码** —— 绕开 iOS `__TEXT` 只读限制，非越狱可用。

## 文件

```
dylib/build.sh            交叉编译（xcrun -sdk iphoneos clang -arch arm64 -dynamiclib）
dylib/src/il2cpp_api.*    dlsym 解析 19 个 il2cpp 导出符号
dylib/src/h2cheat.m       bootstrap + CADisplayLink 主循环 + ESP/自瞄/数值
dylib/src/overlay.*       UIKit 覆盖层 + 悬浮菜单
tools/inject.py           LIEF 注入 + 重打包 IPA
```

## 功能

左上角 **H2** 悬浮按钮打开面板：ESP 透视 / 自瞄 / 无敌 / 无后座 / 无限弹药 / 伤害×3。

日志：`idevicesyslog | grep "\[h2\]"`，`boot ok player=… weapon=… find=… w2s=…` 全非空才算接通。
