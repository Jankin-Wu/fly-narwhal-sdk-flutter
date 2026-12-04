# flynarwhal_sdk_example

`flynarwhal_sdk` 的最小演示应用（macOS 桌面）。

```bash
./tool/run.sh          # 默认 release
./tool/run.sh dev      # 显式 dev
```

在应用中填入飞鲸服务端地址与 FNK2 授权码后，可以检查服务端版本、激活授权码、
读取授权信息、查询智能分析状态与片头片尾分段、读取硬件加速能力，或对未类型化的
`/api/**` 接口发起通用请求。结果会显示在页面下方的日志区域。

完整的使用说明见仓库根目录的 [README](../README.md)。
