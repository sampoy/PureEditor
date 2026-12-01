# PureEditor

一款 macOS 原生分栏 Markdown 编辑器。在 Finder 打开一份 Markdown 文件，左侧编辑原文，右侧实时预览。支持标题目录、HTML 预览和 PDF 导出。

[官网下载 macOS 版](https://pureeditor.pages.dev/)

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
