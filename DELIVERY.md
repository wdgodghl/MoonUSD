# 交付验证记录

本文对应 [最终验收边界](ACCEPTANCE.md)，记录可复现的实现证据。注册表发布单独记录，不以本地打包替代。

**本页记录已有基础阶段。最终承诺已经扩大，现有通过记录不代表新增 E1–E9 已完成。** 当前 56 项测试、27 组对照和基础规模回归，不能替代新增的 80 组正向、40 组负向、20 个资产样本及更大规模要求。

## 扩展承诺状态

| 项目 | 当前状态 |
| --- | --- |
| E1 USDC 读取 | 待实现；当前仅 USDA |
| E2 USDZ 读写 | 待实现 |
| E3 完整常用类型、连接及列表表达 | 已有基础类型；扩展待实现 |
| E4 扩展组合 | 已有子图层/引用/受限变体；新增机制待实现 |
| E5 变换与空间查询 | 待实现 |
| E6 Mesh/Primvar/Camera 高层 API | 已有原始属性交换；高层查询与校验待实现 |
| E7 基础材质网络交换 | 待实现 |
| E8 原生实例与 PointInstancer | 待实现 |
| E9 编辑、意见来源与真实资产 | 已有基础编辑与重组；命名空间编辑、来源及扩展资产验证待实现 |

新增五个工作流、跨格式/外部资产/大规模验证，以及注册表发布均须另补证据。

## 功能证据

| 承诺 | 实现与验证入口 |
| --- | --- |
| F1 场景模型与编辑 | `model_test.mbt`、`path_test.mbt`、`value_test.mbt`；输入、Store 和 Stage 所有权隔离 |
| F2 USDA 读写 | `lexer_test.mbt`、`parser_test.mbt`、`writer_test.mbt`；对照场景全部执行写出后重开 |
| F3 子图层 | `composition_test.mbt`；`sublayer-order.json`、`nested-relative.json`、`metadata-dictionaries.json` |
| F4 引用 | `references_test.mbt`；`internal-reference.json`、`reference-order.json`、`reference-append.json`、`reference-clear.json`、`reference-edits.json` |
| F5 受限变体 | `variants_test.mbt`；`variant-local.json`、`variant-layer.json`、`variant-reference.json`、`variant-over-reference.json`、`variant-unselected.json`、`variant-cleared.json` |
| F6 动画 | `time_test.mbt`；`sample-strength.json`、`animated-arrays.json`、`float-precision.json` 与动画工作流 |
| F7 属性元数据 | `attribute_metadata_test.mbt`；`primvar-metadata.json`、`sample-metadata.json`，比较保留与强层覆盖 |
| F8 API/文件/场景包 | `api/`、`tools/file-host.mjs`、`tools/moonusd.mjs`；`tools/test-host.mjs` 比较检查和扁平化结果 |
| F9 诊断与约束 | `diagnostics_test.mbt`、`negative_test.mbt`；文件适配器另检查目录与符号链接边界、URI、缺失资产和退出码 |

## 三个完整工作流

1. `examples/variants.json` / `examples/files/scene.usda`：同一资产两处引用、high/low 选择、镜头覆盖和关系目标映射。查询预期为 faces `100` / `10` 和标签 `shot override`，Low 不包含 High 的 Detail 子树。
2. `examples/animation.json`：位移、缩放、整数和 token 状态的时间查询；覆盖区间内、端点、区间外与 Held 模式。强层默认值和样本覆盖由 `sample-strength.json` 对照。
3. `moon run cmd/mesh`：通过公共 MoonBit API 创建网格、拓扑、颜色插值域和单位，输出 USDA。`tools/test-host.mjs` 与场景样例比较完整结果，`tools/verify_openusd.py` 用 OpenUSD 打开并检查数据。

## 测试规模和复现

- 56 项 MoonBit 测试，包含正常、错误和隔离性路径；wasm、wasm-gc、js、native 的 Debug/Release 模式均通过本地检查。
- 27 个独立正向场景包分别比较组合结果及导出重开后的结果，另验证程序化网格。对照内容含类型、默认值、采样、关系目标、各层元数据和指定时间查询。
- `negative_test.mbt` 包含 14 个独立错误输入；其他测试另覆盖多集合/嵌套变体、元数据类型、重复采样、缺失 defaultPrim、解析位置及目录约束。
- `scale_test.mbt` 包含 5,000 Prim 的宽场景读写/组合、32 级层级与 32 个依赖图层；验证数量和具体值，不只检查程序退出。
- 编译器固定验证基线：`v1.0.0-rc1+3c0520448 (2026-11-26)`。CI 使用最新工具链并检查最低版本，实际版本随运行日志记录；不承诺未经验证的未来编译器兼容性。
- 参考环境：Node.js 22（CI），Python 3.12、`usd-core==26.11`。OpenUSD 为测试依赖。

```sh
moon check --target all --deny-warn
moon build --target all --deny-warn
moon test --target all --deny-warn
moon test --target all --release --deny-warn
moon build --target js --release --deny-warn
node tools/test-host.mjs
python -m pip install -r tools/requirements-oracle.txt
python tools/verify_openusd.py
python tools/check-package.py
moon fmt
moon info
git diff --exit-code
```

Linux、macOS、Windows 的流水线执行构建、测试、文件工作流和打包消费检查；Linux 另外执行 OpenUSD 对照。状态与日志见 [GitHub Actions](https://github.com/wdgodghl/MoonUSD/actions/workflows/stable_check.yml)。

## 分发和许可证

`.moonignore` 排除宿主工具、测试、示例、构建目录及私人文件目录。`tools/check-package.py` 检查归档清单，然后解压到临时 workspace，在独立消费项目中编译公共 API，并在 wasm-gc/js/native 运行变体场景。该验证不调用注册表发布。

源码采用 Apache-2.0，附带 LICENSE、NOTICE 与 SOURCES.md；测试场景为项目编写，没有复制外部资产。

**发布状态：mooncakes.io 尚未发布，注册表安装验证尚未进行。** 这两项保留为发布验收门槛；已完成的是源码交付、本地打包和外部项目使用打包源码的验证。
