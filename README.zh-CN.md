# BooksHelper

[English](README.md)

BooksHelper 是一款 macOS 菜单栏应用。它在 Apple Books 阅读窗口旁显示译文或简短总结，跟随你翻页，并使用你选择的目标语言。

![Apple Books 阅读窗口与 BooksHelper 翻译侧栏](docs/images/bookshelper-translation-sidebar.png)

## 使用要求

- 当前构建要求 macOS 27.2 或更高版本。
- 辅助功能权限，用于读取 Apple Books 当前页的文本和排版位置。
- 总结和 Ollama 翻译需要运行中的 Ollama 服务和已安装的文本模型。BooksHelper 通过 `127.0.0.1:11434` 连接本机 Ollama。

源码也可以将部署目标设为 macOS 26.0 后编译。若要为 macOS 15 构建，需要给两个在 macOS 26 引入的系统翻译错误码加上版本判断。Apple Books 集成尚未在这两个较早版本上实测。

## 安装

签名并公证的构建计划通过 GitHub Releases 发布。目前可以用 Xcode 打开 `BooksHelper.xcodeproj`，选择 `BooksHelper` scheme，在本机运行。

## 使用方法

1. 从 BooksHelper 的菜单栏图标选择「Enable Books Text Access…」，在系统设置的「隐私与安全性 → 辅助功能」中启用 BooksHelper。
2. 在 Apple Books 里打开一本书。侧栏会出现在阅读窗口旁，并随翻页更新。
3. 在菜单栏的「Translation → Translate To」选择目标语言。用侧栏顶部的「Translate」「Summary」或「Key Vocabulary」切换视图。

BooksHelper 默认使用 macOS 系统翻译。若要用本机模型翻译，在「Translation → Engine」选择「Ollama」，再到「Translation → Model」选择模型。总结和重点词汇使用本机 Ollama。「Key Vocabulary」从当前可见页面提取最多六个词条，保留原文，并用目标语言给出简短定义。在该标签页中，可通过「Translation → Model」选择 Ollama 模型。

要使用 OpenAI，在「Translation → OpenAI Settings…」保存 API Key，再到「Translation → Engine」选择「OpenAI」。密钥存入 macOS 钥匙串。OpenAI 只接收当前可见且需要翻译的正文，代码块在侧栏保留原样。

使用 Ollama 或 OpenAI 翻译时，译文会边生成边显示。翻译过程中，尚未被译文覆盖的原文会留在原位。已完成的结果保存在内存缓存中，回翻时可以直接显示。

## 代码结构

- `BooksHelper/Reading` 读取当前页，并确定各段落的位置。
- `BooksHelper/Sidebar` 管理侧栏、文本排版和动画。
- `BooksHelper/Translation` 处理系统翻译、Ollama 和 OpenAI 请求，以及结果缓存。
- `BooksHelperTests` 和 `BooksHelperUITests` 分别存放单元测试和界面测试。
- `Scripts/test-system-menu-bar.swift` 验证 macOS 菜单栏中的语言切换。

## 运行测试

可以在 Xcode 中使用 `BooksHelper` scheme，或在仓库根目录运行以下命令。

```sh
xcodebuild -project BooksHelper.xcodeproj -scheme BooksHelper \
  -configuration Debug -destination 'platform=macOS' \
  -derivedDataPath /tmp/books-helper-validation CODE_SIGN_IDENTITY=- \
  -parallel-testing-enabled NO test
```

界面测试使用示例阅读页和模拟译文。要测试真实的 macOS 菜单栏，先退出正在运行的 BooksHelper，再从具有辅助功能权限的终端运行以下命令。

```sh
swift Scripts/test-system-menu-bar.swift \
  /tmp/books-helper-validation/Build/Products/Debug/BooksHelper.app
```

## 许可证

BooksHelper 源码采用 [MIT 许可证](LICENSE)。截图中的第三方素材仍适用各自的权利条款。
