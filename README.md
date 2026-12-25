# 词径 WordTrail · 雅思词卡

为备考雅思学术类考试的学生设计。可以从阅读材料提取单词，翻卡听音、核对搭配，再用挖空的例句复习。词库含 8 个主题、120 张词卡和 262 个可匹配的英文原形及常见变形。词条选取、例句和演示短文用于教学原型，没有使用官方试题，也不承诺考试成绩。

## 从这里开始

**请先完整解压**，保留各文件夹的相对位置。Windows 或 Mac 上用桌面 Chrome 打开 [打开词径.html](打开词径.html)，不需要安装开发工具。首次图片识别会读取随包的 9 MB 离线组件。只复制 HTML 会失去图片识别功能。不要在压缩包预览窗口中直接运行。

- [产品设计与验证 PDF](词径-产品设计与验证.pdf) 共 4 页，说明用户、两个痛点、三个核心功能与技术项。[可编辑 HTML](说明/产品设计与验证.html) 与界面实拍位于说明目录。
- [操作演示 MP4](词径-操作演示.mp4) 为约 1 分钟的网页原型操作实录，带中文字幕，静音。操作等待时间经过剪辑。
- [WordTrail.xcodeproj](WordTrail.xcodeproj) 为 iOS 原生工程。三个 target 分别对应应用、单元测试和界面测试。无需为 iOS 工程安装浏览器或 OCR 依赖。

## 一分钟走完三个功能

1. **学新词**　先看 sustainable，点右上角收藏，再翻卡看释义、搭配和例句。选「忘了」后，下一张卡会出现，刚才的词 10 分钟后到期。收藏或单纯翻面不计入进度。
2. **复习**　选择「语境填空 → 复习全部已学词」，补出 sustainable，核对拼写后自评。未到期也能练习，原提醒不会被推迟。也可切换到「看词回忆」或单独练习需巩固的词。
3. **阅读摘词**　选择「试读示例图片」。核对识别结果，点「全不选」，再选 biodiversity 和 habitat，加入摘词并学习。原图中的 habitats 归入 habitat。打开「词库 → 摘词」可再次找到这两张卡。

词库是上述三项共用的查询和筛选入口。网页快捷键包括空格翻卡、S 朗读、数字 1 至 3 自评、Enter 核对填空和 Esc 结束当前练习。扬声器需要本机安装英语语音。词库中可选择全部、已学、收藏、摘词和需巩固。移出「摘词」分组不删除复习记录。

## 技术项与复验位置

| 选项 | iOS 原生实现 | 如何复验 |
| --- | --- | --- |
| b　AI | Vision 英文 OCR 与 Natural Language 词元分析。检测结果限定在内置词库，允许人工改字 | 阅读摘词中使用示例图片和自选照片，对比示例原文 |
| c　两类传感器 | 相机采集段落，Core Motion 陀螺仪连续测角速度，稳定时提示拍摄 | 在 iPhone 上移动再稳住手机，退出拍照停止采样。模拟器可选图片 |
| d　多线程与网络 | 后台识别、词形提取与解析。URLSession 下载阅读 JSON，经检查后原子保存 | 运行随包服务，点击「课堂阅读材料」，随后断网读取缓存 |
| e　图像与音频 | Image I/O 校正照片方向并降采样，AVSpeechSynthesizer 朗读单词和例句 | 导入带方向信息的照片，点击词卡两处扬声器 |

网页版与原生版读取同一份词库，采用同一套复习规则。网页用 Tesseract.js 在 Web Worker 内运行英文识别，用词形表匹配。浏览器拍照入口交给系统文件选择器，手机防晃提示只在 iOS 真机版提供。两版的进度各自保存在当前设备，不会同步。

## 在 Mac 上运行

1. 使用 Xcode 16 或更高版本，建议先选 Xcode 16.4、Swift 6.1.2 及 iOS 17 以上的 iPhone 模拟器。打开 WordTrail.xcodeproj，选择 WordTrail 方案并运行。真机需要在 Signing & Capabilities 中选择自己的团队，必要时更换 Bundle ID。
2. 在项目根目录运行下列命令。测试脚本会为网络用例启动临时本机服务并在结束时关闭。单独运行 swift test 时，若没有测试服务环境变量，会跳过一项联网用例。

```bash
python3 -B Checks/verify.py --static
python3 -B Checks/verify.py
python3 -B Checks/verify.py --ios
```

第三条额外选择本机已安装的 iPhone 模拟器运行 xcodebuild test。结果写到 .test-output 下的时间目录。界面自动化使用隔离的测试存档。GitHub Actions 配置会在推送到 main 时自动运行 `WordTrail iOS verification`，也可以在 Actions 中手动选择该工作流并点击 Run workflow。项目内容应放在独立仓库根目录并保留 .github 文件夹。不要覆盖期中仓库，也无需提供账号、令牌或签名证书。

### 可选的课堂材料

```bash
python3 Lessons/server.py
```

保持窗口开启，在同一台电脑的 Chrome 或 iOS 模拟器里打开「阅读摘词 → 课堂阅读材料 → 获取阅读材料」。默认地址为 `http://127.0.0.1:8734/reading.json`。Ctrl+C 停止服务后仍可读取缓存。服务只监听本机，真机可使用自有 HTTPS 地址，浏览器端还需允许跨域读取。只接收带 title 和 text 的 JSON，最大 32 KiB，标题不超过 72 字符，正文 20 至 6000 字符，至少含一个词库词条。只主动发起 GET，不上传照片和学习记录。

### 可选的网页检查

```bash
python3 Web/build.py --check
npm install --no-save --no-package-lock playwright-core
python3 -B Checks/verify.py --web
```

浏览器检查需要 Node.js 20 以上与桌面 Chrome。在非标准路径安装时设置 CHROME_PATH。修改 WordTrail/Words.json 或 Web 中的界面源文件后，用 `python3 Web/build.py` 重新生成网页入口。离线 OCR 库及模型的声明见 [Web/NOTICE.txt](Web/NOTICE.txt)。

## 实测边界

[验证明细](Checks/验证说明.md) 与 [本地日志](Checks/local-run.log) 记录 Windows 上运行的检查。31 项 Swift XCTest 和 22 组浏览器检查通过。这些结果不能证明 Xcode 联编、模拟器 UI、Apple Vision、相机、陀螺仪或系统实际音频输出已经通过。用户应在计划演示的设备上复验这些部分。

课程注明单人独立完成。此项目有 Codex AI 辅助开发，提交人应按课程要求自行理解、复核和说明实际使用的工具与个人贡献。
