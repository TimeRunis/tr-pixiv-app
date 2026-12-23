<h1 align="center">
  <img src="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" width="56" alt=""><br>
  TR Pixiv
</h1>

<p align="center">适用于 Windows、Android 和 iOS 的第三方 pixiv 客户端</p>

<p align="center">
  <a href="https://github.com/TimeRunis/tr-pixiv-app/releases/latest">下载客户端</a> ·
  <a href="#快速开始">快速开始</a> ·
  <a href="#开发与构建">开发与构建</a>
</p>

<p align="center">
  <a href="docs/promo/windows-themes.gif"><img src="docs/promo/windows-themes.gif" width="70%" alt="Windows 发现页浅色与深色主题，左侧导航栏和三列推荐作品"></a>
  <a href="docs/promo/mobile-themes.gif"><img src="docs/promo/mobile-themes.gif" width="28%" alt="移动端窄屏发现页深色与浅色主题，双列推荐作品和底部浮动导航"></a>
</p>

用 TR Pixiv 浏览插画和漫画，关注喜欢的画师。Ugoira 动图可以边加载边播放，也可以导出为 GIF 或动态 WebP。

## 快速开始

从 [GitHub Releases](https://github.com/TimeRunis/tr-pixiv-app/releases/latest) 下载适合设备的安装包。Windows x64 用户解压整个 ZIP 后运行 `tr_pixiv.exe`，Android 用户安装 APK。iOS 提供未签名 IPA，需要自行签名后安装。

在「发现」页粘贴 pixiv 作品链接、分享文案或作品 ID，点击「打开」即可看图。也可以直接浏览推荐作品和排行榜。登录后，在「关注」页就能看到已关注画师的新作。

如果需要代理，进入「设置 → 浏览与链接 → 代理连接」，选择 HTTP 或 SOCKS5。假设代理运行在这台设备上，监听端口为 `7897`，主机就填 `127.0.0.1`，端口填 `7897`。点击「测试连接」，成功后再点「保存并应用」。

## 浏览与保存

- **搜索作品**　输入关键词时会显示标签建议。可以按标签、标题或简介匹配，再按作品类型、排序和内容分级筛选。
- **看图与翻页**　轻点画面显示工具栏，可在标准图和原图之间切换。多页作品支持左右滑动，Windows 上也可以按住鼠标拖动翻页。
- **播放动图**　Ugoira 加载出第一帧后即可播放，支持暂停和 0.5×、1×、2× 变速。全部帧加载完成后，打开「导出与转发动图」选择格式。
- **关注画师**　点击作品下方的作者名进入画师主页。登录后可关注画师、点赞或收藏作品。
- **管理缓存**　在「设置 → 缓存」分别查看和清理图片、动图缓存。两类缓存默认不限大小，设备空间有限时可分别设置上限。

在「设置 → 外观」可以切换浅色、深色或跟随系统，并调整默认图片画质。应用默认在启动时检查剪贴板中的作品链接，可在「设置 → 浏览与链接」关闭。

## 开发与构建

项目使用 [Flutter 3.50.2](.fvmrc)，通过本地路径引用 [TR Flutter UI](https://github.com/TimeRunis/tr-flutter-ui)。以 Windows 为例，安装 [FVM](https://fvm.app/) 和开发工具后，在本仓库根目录执行以下命令。

```sh
git clone https://github.com/TimeRunis/tr-flutter-ui.git ../../projects/tr-flutter-ui
fvm use 3.50.2
fvm flutter pub get
fvm flutter run -d windows
```

- **Windows** 需要 Visual Studio 的「使用 C++ 的桌面开发」工作负载。运行 `fvm flutter build windows --release` 构建发布版。
- **Android** 需要 Android SDK 和 JDK 21。[Gradle 配置](android/app/build.gradle)会在配置阶段读取 `keys/key.properties`，请先配置自己的签名密钥。直接分发时运行 `fvm flutter build apk --release` 可得到仅含 arm64-v8a 的小包，发布全部架构时运行 `fvm flutter build apk --release --split-per-abi`，分别上传 `app-arm64-v8a-release.apk`、`app-armeabi-v7a-release.apk` 和 `app-x86_64-release.apk`。请勿提交密钥或密码。
- Android 更新检查会按设备 ABI 选择对应 APK。Release 中需要保留上述三个架构文件，并使用同一签名密钥，系统安装更新时才会接受新包。
- **iOS** 需要 macOS 和 Xcode。未签名 IPA 的打包步骤见 [iOS 构建工作流](.github/workflows/ios-release-ipa.yml)。

---

TR Pixiv 是非官方客户端，与 pixiv 株式会社无关联。预览动图由应用界面截图拼合，作品版权归原作者及相关权利人所有。保存和分享作品时，请遵守创作者的授权范围及 [pixiv 使用条款](https://policies.pixiv.net/)。
