# MoonUSD

[![CI](https://github.com/wdgodghl/MoonUSD/actions/workflows/stable_check.yml/badge.svg)](https://github.com/wdgodghl/MoonUSD/actions/workflows/stable_check.yml)

MoonUSD 是 MoonBit 原生的 USD 场景描述与组合库。我希望让 MoonBit 工具直接读取、编辑和组合 USD 场景，为资产流水线、场景编辑器、渲染与仿真程序提供可复用的基础设施。

当前 `0.1.1` 实现了一个明确限定的 USDA 与组合子集：层级场景、带类型属性、关系、稳定文本读写、有序子图层、内外部引用、引用列表编辑、时间采样及场景扁平化。核心处理全部使用 MoonBit，不需要在运行时调用 OpenUSD、Python 或 Three.js。完整支持范围见 [COMPATIBILITY.md](COMPATIBILITY.md)。

本届最终交付的必做功能、变体限制、对照测试和发布门槛统一记录于 [最终验收边界](ACCEPTANCE.md)。该文档描述目标，当前支持状态以兼容性文档为准。

## 获取和运行

需要 Git 和 MoonBit，编译器最低版本为 **`moonc 1.0.0-rc1`**。本地验证版本为 `v1.0.0-rc1+3c0520448`。Node.js 22 用于文件命令行接口；核心库和 MoonBit 示例不依赖 Node.js。

```sh
git clone https://github.com/wdgodghl/MoonUSD.git
cd MoonUSD
moon check --target all --deny-warn
moon run cmd/main
```

示例先创建一个带时间采样的 Cube 资产，再通过引用装配到 `/World/Box`。输出包含 `animated size at frame 5 = 2` 和可重新打开的扁平化 USDA。

当前通过源码提供使用方式，尚未发布到 mooncakes.io；发布准备完成后将提供注册表安装说明。

## MoonBit API

在包的 `moon.pkg` 中导入 `"wdgodghl/moonusd"`，随后使用 `@moonusd`。完整可运行代码见 [cmd/main/main.mbt](cmd/main/main.mbt)，公开签名见 [pkg.generated.mbti](pkg.generated.mbti)。

```moonbit
let layer = @moonusd.parse_layer(
  "scene.usda",
  "#usda 1.0\ndef Cube \"Box\" { double size = 2 }",
)
let store = @moonusd.LayerStore::new()
store.add(layer)
let stage = @moonusd.compose(store, "scene.usda")
let size = stage.attribute_value("/Box", "size")
let text = @moonusd.write_layer(stage.to_layer("flattened.usda"))
```

这些 API 会抛出可处理的 `UsdError`，调用方应使用 `try/catch` 或声明错误效果。`LayerStore.add` 保存副本，`Stage` 返回独立的查询副本；修改输入图层不会改变已组合的场景。

## 文件命令行与三个场景

命令行接受 JSON 场景包：`root` 是根图层的逻辑标识，`layers` 将各标识映射到 USDA 文本，`queries` 描述属性查询。包内显式提供所有依赖图层，适合浏览器上传、批处理和可复现工具集成。

```sh
moon build --target js --release
node tools/moonusd.mjs inspect examples/assembly.json
node tools/moonusd.mjs flatten examples/assembly.json _build/assembly.usda
node tools/moonusd.mjs inspect examples/animation.json
node tools/moonusd.mjs inspect examples/mesh.json
```

| 场景 | 输入与处理 | 可观察输出 |
| --- | --- | --- |
| 资产装配与镜头覆盖 | 引用独立 Box 资产，通过子图层和局部意见调整尺寸 | `/World/Box/Mesh.size = 4`；关系路径随引用映射；导出单图层 USDA |
| 动画数据检查 | 加载 Actor 的位移采样，在第 5 帧查询插值与保持模式 | 线性位移 `[5, 10, 15]`；保持位移 `[0, 0, 0]`；整数帧值保持为 `1` |
| 程序化网格交换 | 读取三角形顶点、拓扑、显示颜色和单位信息 | 结构化 JSON 可供渲染器使用；可导出后交给 OpenUSD 打开 |

JSON 中 `int64` 的十进制文本保持精确；JavaScript 消费方需要自行选择支持大整数的 JSON 读取方式。场景包是 MoonUSD 的宿主接口格式，USD 交换格式为 USDA。

## 验证

```sh
moon check --target all --deny-warn
moon build --target all --deny-warn
moon test --target all --deny-warn
moon test --target all --release --deny-warn
moon fmt
moon info
git diff --exit-code
```

核心测试覆盖路径与类型校验、所有权隔离、词法与解析错误、读写往返、图层强弱顺序、引用与重映射、时间采样及失败路径。CI 在 Linux、macOS、Windows 上执行检查、构建和四种后端的测试，并在 Linux 上运行 OpenUSD 对照。

对照测试需要独立 Python 3.12 环境，OpenUSD 只用于测试：

```sh
python -m pip install -r tools/requirements-oracle.txt
moon build --target js --release
python tools/verify_openusd.py
```

当前 11 组场景分别比较组合结果及导出 USDA 重新打开后的结果，参考版本固定为 `usd-core==26.11`。测试范围包含已创作属性、关系目标和指定时间查询，不代表完整 USD 一致性认证。

## 结构和后续工作

`path.mbt`、`value.mbt`、`model.mbt` 提供场景模型；`lexer.mbt`、`parser.mbt`、`writer.mbt` 处理文本；`composition.mbt`、`references.mbt`、`time.mbt` 负责组合与采样；`inspection.mbt` 与 `api/` 提供宿主接口。`tools/moonusd.mjs` 只负责文件读写和参数处理。

属性元数据和浮点精度规范化已加入实现，变更见 [CHANGELOG.md](CHANGELOG.md)。后续补齐受限变体、普通 USDA 文件入口、诊断和对照场景，并发布到 mooncakes.io。类型集合和排除项已在验收范围中固定；USDC、USDZ、完整组合算法、Schema fallback、材质求值和渲染不纳入本届交付。

## 来源与许可证

MoonUSD 使用 **Apache-2.0** 许可证，依据公开规范独立实现。参考项目、相关 MoonBit 实现及许可证边界见 [SOURCES.md](SOURCES.md)；项目许可证见 [LICENSE](LICENSE)。
