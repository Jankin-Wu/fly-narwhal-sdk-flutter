# flynarwhal_sdk

飞鲸影视（FlyNarwhal / trim.media）服务端 SDK，Flutter / Dart 版本。

仓库地址：<https://github.com/Jankin-Wu/fly-narwhal-sdk-flutter>。仓库根目录就是包根目录，
可以直接作为 git 依赖引用。

- 默认 **release** 编译；dev 必须显式指定。
- release 需要白盒程序。仓库内置 macOS / Windows / Linux × arm64 / x64 六个架构，
  构建时按目标平台自动只打包需要的那一个，无需额外下载或手动准备。
- dev 不加载白盒程序，其余行为与 release 相同。
- release 仅支持 macOS / Windows / Linux 桌面；Android / iOS / Web 请使用 dev 模式，
  或通过 `SdkConfig.whiteboxPath` 指定平台兼容的库。

## 引用

在消费方 `pubspec.yaml` 中加入 git 依赖（仓库根目录即包根目录，不需要 `path`）：

```yaml
dependencies:
  flynarwhal_sdk:
    git:
      url: https://github.com/Jankin-Wu/fly-narwhal-sdk-flutter.git
      ref: master        # 也可填 tag 或 commit
```

```bash
flutter pub get
```

## 编译模式

release 是默认模式，直接构建即可：

```bash
flutter build macos
```

dev 需要显式指定：

```bash
flutter run -d macos --dart-define=FLY_SDK_MODE=dev
```

模式在编译期确定：`FLY_SDK_MODE=release`（默认）或 `FLY_SDK_MODE=dev`。

## 架构

白盒库按**构建目标平台**自动选择并打包，宿主平台只作为推断兜底：

| 构建目标 | 打包的白盒 |
|---|---|
| macOS | `darwin`（Flutter 默认构建 arm64 + x86_64 通用应用，框架同时包含两个切片） |
| Windows | `windows-x64` 或 `windows-arm64`，跟随构建目标 |
| Linux | `linux-x64` 或 `linux-arm64`，跟随构建目标 |

通常不需要手动指定。交叉编译或特殊场景可以覆盖：

```bash
FLY_SDK_WB_ARCH=arm64 flutter build windows
FLY_SDK_WB_ARCH=arm64 flutter build linux
FLY_SDK_WB_OS=linux FLY_SDK_WB_ARCH=arm64 flutter build linux
```

`FLY_SDK_WB_ARCH` / `FLY_SDK_WB_OS` 的优先级高于自动推断。修改后建议先
`flutter clean` 再构建，确保构建系统重新选择库。

macOS 会自动跟随应用的 `ARCHS`：通用构建（Flutter 默认）打包 arm64 + x86_64 两个切片，
单架构构建只打包对应切片。通常不需要设置 `FLY_SDK_WB_ARCH`；如需强制指定，也可以显式设置。

如需完全自定义加载路径，可在初始化时传入 `SdkConfig.whiteboxPath`。

## 初始化

```dart
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

final client = await FlyNarwhalClient.create(
  SdkConfig(
    baseUrl: 'https://nas.local:5666', // 媒体 API 地址，运行时提供
    authCode: 'FNK2_...',              // 授权码，运行时提供
  ),
);

print(await client.server.getVersion());
client.close();
```

`/api/**` 与媒体 API 不在同一 origin 时，再传 `serverBaseUrl`：

```dart
final client = await FlyNarwhalClient.create(
  SdkConfig(
    baseUrl: 'https://nas.local:5666',
    serverBaseUrl: 'https://nas.local:5367',
    authCode: const String.fromEnvironment('FLY_AUTH_CODE'),
  ),
);
```

## 主要 API

```dart
// 服务端
await client.server.getVersion();
await client.server.activate(instanceLabel: 'my-app');
await client.server.me();

// 媒体库
await client.media.login(username: 'user', password: 'secret');
await client.media.userInfo();
final libraries = await client.media.mediaDbList();
final items = await client.media.itemList(
  ItemListQuery(ancestorGuid: libraries.first.guid, pageSize: 20),
);
final playInfo = await client.media.playInfo(
  itemGuid: items.list.first.guid,
  mediaGuid: libraries.first.guid,
);
final streams = await client.media.streamList(items.list.first.guid);
final link = await client.media.playVideo(
  PlayPlayRequest(
    mediaGuid: streams!.videoStreams.first.mediaGuid,
    videoGuid: streams.videoStreams.first.guid,
    videoEncoder: 'h264',
    resolution: streams.videoStreams.first.resolutionType,
    bitrate: streams.videoStreams.first.bps,
    audioGuid: streams.audioStreams.first.guid,
  ),
);
```

未包装的接口可以用通用请求，会自动带上认证与响应处理：

```dart
final data = await client.media.request(
  '/v/api/v1/media/db/list',
  method: 'POST',
  body: {'req': 'mediadb.list'},
);
final bytes = await client.media.requestBytes(
  '/v/api/v1/sys/img',
  query: {'url': '...'},
);
```

## Demo

```bash
cd example
./tool/run.sh          # 默认 release
./tool/run.sh dev      # 显式 dev
```

Demo 是 macOS 桌面应用；其他平台可自行调整 `flutter run -d <device>`。

## 测试

```bash
flutter pub get
flutter test --dart-define=FLY_SDK_MODE=dev
flutter test --dart-define=FLY_SDK_MODE=release
```

## 凭据

授权码（FNK2）与服务地址由使用方在运行时提供，不应提交到仓库。`example/` 中的凭据
仅用于本地演示，未写入版本控制。

## License

AGPL-3.0
