# PureEditor

一款 macOS 原生分栏 Markdown 编辑器。在 Finder 打开一份 Markdown 文件，左侧编辑原文，右侧实时预览；同时支持 HTML、`.crt` / `.pem` / `.key` 等证书密钥及常见代码文件默认源码模式轻编辑，支持标题目录、HTML 预览和 PDF 导出。

![PureEditor 分栏编辑周末手记，左侧为大纲与 Markdown 源码，右侧为实时预览](docs/screenshots/apple.png)

[官网下载 macOS 版](https://pureeditor.pages.dev/)

## 三种主题

同一份《周末手记》在三种主题下的预览。点击图片可查看完整编辑窗口。

| 原生极简 | Bear 阅读 | Linear 极客 |
| :---: | :---: | :---: |
| [![原生极简预览细节](docs/screenshots/apple-detail.png)](docs/screenshots/apple.png) | [![Bear 阅读预览细节](docs/screenshots/bear-detail.png)](docs/screenshots/bear.png) | [![Linear 极客预览细节](docs/screenshots/linear-detail.png)](docs/screenshots/linear.png) |

## 从源码运行

需要 macOS 14 或更高版本，以及包含 Swift 6.2 或更高版本的 Xcode 工具链。

```sh
git clone https://github.com/sampoy/PureEditor.git
cd PureEditor/app
swift run PureEditor
```

在同一目录运行 `swift test` 可执行核心测试。运行 `bash scripts/build_app.sh` 可生成 `dist/PureEditor.app` 和用于分发的 ZIP 文件。

## 反馈与许可

遇到渲染问题时，欢迎在 Issues 附上 macOS 版本、最短可复现的 Markdown 片段和预期效果。

[MIT License](LICENSE)
