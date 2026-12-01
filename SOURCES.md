# Sources and implementation provenance

MoonUSD implements scene behavior in MoonBit using the following public references:

- [USD introduction](https://openusd.org/release/intro.html): scene data, layers, composition and authoring concepts.
- [AOUSD Core Specification](https://github.com/aousd/specifications-public/tree/main/core): published core semantics.
- [OpenUSD](https://github.com/PixarAnimationStudios/OpenUSD), compatibility oracle `usd-core==26.11`, reporting `Usd.GetVersion() == (0, 26, 11)`: an external reference implementation for differential tests. See the [PyPI package](https://pypi.org/project/usd-core/26.11/).
- [mizchi/three](https://github.com/mizchi/three-mbt): adjacent MoonBit JavaScript bindings exposing Three.js USD loading and USDZ export. MoonUSD targets native scene data and composition semantics.

OpenUSD's source license is TOST 1.0. No OpenUSD C++ implementation, third-party fixture, or sample asset is copied into this repository. Test scenes are authored for this project. The external OpenUSD installation used for comparison retains its own license and notices.

The repository's Apache-2.0 license covers MoonUSD code and project-authored fixtures; it does not relicense external projects, their documentation or assets. This project is not an official Pixar or AOUSD distribution.
