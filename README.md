# flynarwhal_sdk

飞鲸影视（FlyNarwhal）服务端 SDK，Flutter / Dart 版本。

仓库地址：<https://github.com/Jankin-Wu/fly-narwhal-sdk-flutter>。仓库根目录就是包根目录，
可以直接作为 git 依赖引用。

本 SDK 只调用**用户自己的飞鲸影视服务端**的 `/api/**` 接口，不包含飞牛影视（fnOS）
媒体接口，也不包含其 Authx / Signx 签名。所有请求使用 FNK2 授权码 + Fnauth 签名，
release 模式额外携带由白盒程序生成的 Fnwb 构建证明。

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
    serverBaseUrl: 'http://nas.local:5365', // 飞鲸服务端地址，运行时提供
    authCode: 'FNK2_...',                    // 授权码，运行时提供
  ),
);

print(await client.server.getVersion());
client.close();
```

`serverBaseUrl` 指向飞鲸影视服务端本身（不是 NAS 的飞牛影视媒体端口）。
`authCode`、服务地址均由使用方在运行时提供。

### 实例 ID

未传 `SdkConfig.instanceId` 时，SDK 按与桌面客户端相同的规则生成实例 ID：

| 平台 | 形状 | 示例 |
|---|---|---|
| macOS | `<机型>-<芯片>-<client>-<6hex>` | `mac-m4pro-myapp-c5e52e` |
| Windows | `windows-<设备名>-<client>-<6hex>` | `windows-va6j500-myapp-1a2b3c` |
| Linux | `<发行版>[-<machine-id 前 8 位>]-<client>-<6hex>` | `ubuntu-a1b2c3d4-myapp-3f9a2b` |

第三段是应用名称，桌面客户端固定为 `fn`。`SdkConfig.instanceIdClient`
未设置或为空白时，SDK 自动读取宿主项目的应用名；也可以显式覆盖：

```dart
SdkConfig(
  serverBaseUrl: 'http://nas.local:5365',
  authCode: 'FNK2_...',
  instanceIdClient: 'myapp',
);
```

需要完全自定义时可直接传 `instanceId`，此时不再生成。

## 主要 API

```dart
// 服务端
await client.server.getVersion();
await client.server.activate(instanceLabel: 'my-app');
await client.server.me();

// 智能分析
await client.analysis.status(type: 'SEASON', guid: seasonGuid);
await client.analysis.segments(episodeGuid);
await client.analysis.hardwareAcceleration();
await client.analysis.getGpuDecodeConfig();
await client.analysis.saveGpuDecodeConfig(
  const GpuDecodeConfigRequest(
    hwAccel: 'gpu0',
    hwAccelEnabled: true,
    hwAccelCpuFallback: true,
  ),
);
await client.analysis.getSmartSkipConfig(userGuid: userGuid);
await client.analysis.saveSmartSkipConfig(
  userGuid: userGuid,
  config: config,
);

// 缩略图精截图
final task = await client.analysis.generateThumbnails(
  ThumbnailGenerateRequest(guid: itemGuid, filePath: mediaPath),
);
final status = await client.analysis.thumbnailStatus(
  guid: itemGuid,
  filePath: mediaPath,
);
final jpeg = await client.analysis.thumbnailSprite(
  guid: itemGuid,
  index: 0,
  generation: status.generation!,
);

// 缩略图定时扫描
final scan = await client.analysis.getThumbnailScanConfig();
final preview = await client.analysis.previewThumbnailCron(
  const ThumbnailCronPreviewRequest(cron: '0 0 3 * * ?', count: 5),
);
await client.analysis.saveThumbnailScanConfig(
  ThumbnailScanConfigRequest(
    enabled: true,
    cron: '0 0 3 * * ?',
    dirs: <String>['/vol1/media'],
  ),
);
final running = await client.analysis.triggerThumbnailScan();
final run = await client.analysis.thumbnailScanRun(running.lastRunId!);
final failures =
    await client.analysis.thumbnailScanRunFailures(running.lastRunId!);

// 弹幕
final danmaku = await client.danmu.getDanmaku(query);

// 弹幕源配置
final source = await client.danmu.getSourceConfig();
await client.danmu.saveDandanRelay(source.dandan);
await client.danmu.saveFallbackServer(
  const DanmuFallbackServer(
    name: 'backup',
    url: 'https://danmu.example',
    enabled: true,
  ),
);
await client.danmu.deleteFallbackServer(serverId);
await client.danmu.saveDandanAccount(source.dandanAccount);
await client.danmu.setDandanPreferred(officialPreferred: true);
final probe = await client.danmu.testDandanAccount(source.dandanAccount);
```

## 错误分类

`classifyFlyNarwhalError` 把异常映射为稳定的类别，不包含任何本地化文案：

```dart
final info = classifyFlyNarwhalError(
  error,
  unsupportedPaths: const {
    '/api/analysis/thumbnails/scan/config',
  },
);
switch (info.kind) {
  case FlyNarwhalErrorKind.network:
    // 可直接重试
    break;
  case FlyNarwhalErrorKind.clientVersion:
    // 提示升级；info.message 是服务端原文
    break;
  case FlyNarwhalErrorKind.unsupportedFeature:
    // 旧服务端没有这个功能，降级隐藏入口
    break;
  default:
    break;
}
if (info.retryable) {
  // network / 5xx
}
```

`kind` 取值为 `config`、`network`、`authCode`、`clientVersion`、`buildProof`、`legacyAuthDisabled`、`unsupportedFeature`、`http`、`business`、`unknown`。网络错误与 5xx 的 `retryable` 为 true，其余为 false。`unsupportedPaths` 只有在 404 且路径精确匹配时才判为 `unsupportedFeature`。

## 弹幕选集与归一化

`/api/danmu/get` 可能按集号、`default` 或旧版 `0`/`1` 返回。`selectDanmaku` 按播放器的规则选出当前集并做过滤排序：

```dart
final payload = await client.danmu.getDanmaku(query);
final selection = selectDanmaku(
  payload,
  episodeNumber: episodeNumber, // 电影传 0
  allowLegacyKeyFallback: true, // 兼容 2.0.0 之前的服务端
);
// selection.key / selection.usedLegacyFallback
// selection.items 已过滤空文本、非法时间并稳定排序
```

非零集号只接受该数字 key，找不到就返回空，不会回退到别的集。整部作品优先 `default`；仅在 `allowLegacyKeyFallback` 为 true 时才回退 `0`/`1` 或单条目 key。

## 分析任务监听

`AnalysisWatcher` 负责轮询状态、处理终止态，并在剧集完成时自动取分段：

```dart
final watcher = AnalysisWatcher(client.analysis);

final snapshot = await watcher.waitForCompletion(
  type: AnalysisTargetType.episode,
  guid: episodeGuid,
  options: const AnalysisWatchOptions(
    pollInterval: Duration(seconds: 10),
    startupGracePolls: 6,
  ),
);
if (snapshot.error != null) {
  // FAILED 或不可重试错误
}
final segments = snapshot.segments;

// 或订阅每次轮询
await for (final update in watcher.watch(
  type: AnalysisTargetType.season,
  guid: seasonGuid,
)) {
  if (update.isTerminal) break;
}

// 提交前探测服务端最低客户端版本
final gate = await watcher.checkClientVersion();
if (!gate.ok) {
  // gate.message 是服务端原文
}
```

默认每 10 秒轮询；`loadSegmentsOnSuccess` 默认为 true，但只有 `AnalysisTargetType.episode` 会请求 `/api/analysis/segments`，季状态没有单集 guid。网络错误和请求超时会自动重试，其他错误以终止快照返回。取消流后会停止后续轮询。`startupGracePolls` 用于提交后服务端尚未进入运行态的宽限轮询。

## 缩略图预览

`client.thumbnailPreview` 内置生成触发、轮询、时间戳定位、sprite 拉取与裁剪、磁盘和内存缓存，调用方只需给出 media guid、文件路径和时间戳：

```dart
final png = await client.thumbnailPreview.getThumbnail(
  guid: itemGuid,
  filePath: mediaPath,
  timestampMs: 65 * 1000,
);
if (png != null) {
  // 该时间点的 PNG 字节。
}
```

取不到时返回 `null`，不会抛出异常；传 `throwOnUnavailable: true` 可改为抛 `ThumbnailPreviewUnavailableException`。

```dart
await client.thumbnailPreview.prefetch(
  guid: itemGuid,
  filePath: mediaPath,
  timestampMs: 65 * 1000,
);
client.thumbnailPreview.invalidate(guid: itemGuid);
await client.thumbnailPreview.clearCache(guid: itemGuid);
```

默认轮询 1 秒、最长等待 60 秒、磁盘缓存上限 500MB、内存保留 4 张解码后的 sheet。需要调整时可直接构造
`ThumbnailPreviewService(client.analysis, config: ThumbnailPreviewConfig(...))`。

未包装的 `/api/**` 接口可以用通用请求，会自动带上 Fnauth / Fnwb 签名与响应解密：

```dart
final data = await client.server.request('/api/client/me');

final bytes = await client.server.requestBytes(
  '/api/analysis/thumbnails/sprite',
  query: {'guid': ..., 'index': 0, 'generation': 1},
);
```

## cron 表达式校验

缩略图定时任务的 cron 表达式可在本地校验，无需请求服务端。规则为 Quartz 方言：6 个字段（秒 分 时 日 月 周）或 7 个字段（末尾加年），日与周必须恰好一个写 `?`。

```dart
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

// 只判断合法性
if (CronExpression.isValid('0 0 3 * * ?')) {
  // ...
}

// 拿到解析结果与错误原因（不抛异常）
final result = CronValidation.check('0 0/30 * * * ?');
print(result.valid);        // true
print(result.description);  // 每 30 分钟（常见形状有中文摘要，否则为 null）

// 需要异常时
try {
  final cron = CronExpression.parse('0 61 * * * ?');
} on CronFormatException catch (e) {
  print(e.message); // invalid minute field "61"
}
```

校验只判断表达式是否合法；需要「接下来几次执行时间」时调用 `client.analysis.previewThumbnailCron(...)` 由服务端计算。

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

MIT
