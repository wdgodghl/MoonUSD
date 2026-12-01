# MoonUSD

MoonUSD 是一个 MoonBit 原生 USD 场景描述与组合库，面向资产处理、场景编辑、渲染和仿真工具。

项目以公开 USD 文档与固定版本的官方 OpenUSD 为行为参考，逐步建设场景数据模型、USDA 读写、图层与引用组合、变体和时间采样能力。当前处于初始开发阶段，支持范围随可运行实现和测试更新。

## 开发

需要 MoonBit `moonc >= 1.0.0-rc1`。

```sh
moon check --target all --deny-warn
moon test --target all
moon run cmd/main
```

## 来源与许可证

项目代码使用 Apache-2.0 许可证。公开规范、参考实现及实现范围记录于 [SOURCES.md](SOURCES.md)。
