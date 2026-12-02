# MoonUSD

[![CI](https://github.com/wdgodghl/MoonUSD/actions/workflows/stable_check.yml/badge.svg)](https://github.com/wdgodghl/MoonUSD/actions/workflows/stable_check.yml)

MoonUSD 是 MoonBit 原生的 USD 场景描述与组合库。我希望让 MoonBit 工具直接读取、编辑和组合 USD 场景，为资产流水线、场景编辑器、渲染与仿真程序提供可复用的基础设施。

当前 `0.1.2` 实现了限定范围内的 USDA 场景编辑、稳定文本读写、子图层与引用组合、受限变体、属性元数据、时间采样、检查及扁平化导出。核心处理全部使用 MoonBit，不需要在运行时调用 OpenUSD、Python 或 Three.js。完整支持范围见 [COMPATIBILITY.md](COMPATIBILITY.md)，逐项验证记录见 [DELIVERY.md](DELIVERY.md)。

本届最终交付的必做功能、变体限制、对照测试和发布门槛统一记录于 [最终验收边界](ACCEPTANCE.md)。该文档描述目标，当前支持状态以兼容性文档为准。

最终承诺已扩展到 USDC 读取、USDZ 读写、完整常用类型、更多组合机制、变换/几何/相机/基础材质网络查询及实例处理。这些扩展属于待实现目标，当前源码未具备全部能力；已有 56 项测试和 27 组对照仅验证基础阶段。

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

在现有项目使用源码库时，可将本仓库和应用放入同一 [MoonBit workspace](https://docs.moonbitlang.com/en/stable/toolchain/moon/module.html)：父目录 `moon.work` 写入 `members = ["MoonUSD", "app"]`，应用 `moon.mod` 声明 `import { "wdgodghl/moonusd@0.1.2" }`。workspace 会从本地成员解析依赖，无需注册表发布。`tools/check-package.py` 自动验证从打包产物创建干净的外部使用项目。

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
node tools/moonusd.mjs inspect examples/variants.json
moon run cmd/mesh
```

普通 USDA 文件入口必须显式指定资产根目录：

```sh
node tools/moonusd.mjs inspect-file examples/files/scene.usda --asset-root examples/files --queries examples/files/queries.json
node tools/moonusd.mjs flatten-file examples/files/scene.usda _build/scene.usda --asset-root examples/files
```

文件适配器只加载资产目录内的依赖，拒绝越界、符号链接别名、URI 与网络访问；库层仍不承担文件 IO。`--queries` 接受与场景包相同的查询数组。两种输入方式的检查数据和扁平化结果由自动化测试比较。

受限变体支持每个 Prim 一个集合、多个选项、无选择/清空选择、较强图层覆盖和引用处选择。API 可调用 `variant_set_name()`、`variant_names()`、`variant()` 查询，以 `set_variant(...)` 创作意见，以 `select_variant(set, choice)` 改变输入图层选择；将更新图层加入 Store 后重新 `compose`。已有 Stage 保持独立。嵌套变体、同一 Prim 多集合及变体内引用不在范围内。

| 场景 | 输入与处理 | 可观察输出 |
| --- | --- | --- |
| 资产装配与镜头覆盖 | 引用独立 Box 资产，通过子图层和局部意见调整尺寸 | `/World/Box/Mesh.size = 4`；关系路径随引用映射；导出单图层 USDA |
| 动画数据检查 | 加载 Actor 的位移采样，在第 5 帧查询插值与保持模式 | 线性位移 `[5, 10, 15]`；保持位移 `[0, 0, 0]`；整数帧值保持为 `1` |
| 程序化网格交换 | 读取三角形顶点、拓扑、显示颜色和单位信息 | 结构化 JSON 可供渲染器使用；可导出后交给 OpenUSD 打开 |
| 双资产变体配置 | `examples/variants.json` 引用同一资产两次，分别选 high/low，再应用镜头覆盖 | `/High.faces = 100`、`/Low.faces = 10`、Low 标签为 `shot override`；只有 High 包含 Detail 子 Prim |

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
node tools/test-host.mjs
python tools/check-package.py
```

当前 27 组场景分别比较组合结果及导出 USDA 重新打开后的结果，参考版本固定为 `usd-core==26.11`，另验证通过 MoonBit API 生成的网格。测试范围包含已创作属性、图层/Prim/属性元数据、关系目标和指定时间查询。核心测试包含 5,000 Prim、32 级层级和 32 个依赖图层的规模回归；负向用例覆盖格式、类型、环路、缺失资产、变体约束、目录越界及资源上限。它们不代表完整 USD 一致性认证。

## 结构和后续工作

`path.mbt`、`value.mbt`、`model.mbt` 提供场景模型；`lexer.mbt`、`parser.mbt`、`writer.mbt` 处理文本；`composition.mbt`、`references.mbt`、`time.mbt` 负责组合与采样；`inspection.mbt` 与 `api/` 提供宿主接口。`tools/moonusd.mjs` 只负责文件读写和参数处理。

变更见 [CHANGELOG.md](CHANGELOG.md)。基础阶段的功能、工作流及本地打包验证已实现；后续按验收边界完成文件兼容、组合、三维查询、实例、真实资产与规模扩展。USDC 读取、USDZ 读写和指定 schema 默认值已纳入最终承诺；原生 USDC 写出、完整 OpenUSD 兼容、渲染和着色器执行继续排除。mooncakes.io 发布及注册表安装验证尚未进行。

## 来源与许可证

MoonUSD 使用 **Apache-2.0** 许可证，依据公开规范独立实现。参考项目、相关 MoonBit 实现及许可证边界见 [SOURCES.md](SOURCES.md)；项目许可证见 [LICENSE](LICENSE)。
