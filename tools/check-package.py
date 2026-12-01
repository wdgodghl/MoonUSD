"""Inspect the archive and consume it from a clean local workspace, without publishing."""
from pathlib import Path, PurePosixPath
import re
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
manifest = (ROOT / "moon.mod").read_text(encoding="utf-8")
version = re.search(r'version\s*=\s*"([^"]+)"', manifest)[1]
subprocess.run(["moon", "package"], cwd=ROOT, check=True)
archive_path = ROOT / "_build/publish" / f"wdgodghl-moonusd-{version}.zip"
with tempfile.TemporaryDirectory(prefix="moonusd-consumer-") as directory:
    directory = Path(directory)
    package = directory / "package"
    consumer = directory / "consumer"
    consumer.mkdir()
    with zipfile.ZipFile(archive_path) as archive:
        names = archive.namelist()
        assert "LICENSE" in names and "moon.mod" in names
        for name in names:
            parts = PurePosixPath(name).parts
            assert not name.startswith("/") and ".." not in parts
            assert not any(part.startswith(".") for part in parts), name
            assert parts[0] not in {"tools", "tests", "api", "cmd", "private", "submission", "申报材料"}, name
            assert not name.endswith(("_test.mbt", "_wbtest.mbt", ".log")), name
        archive.extractall(package)
    (directory / "moon.work").write_text('members = ["package", "consumer"]\n', encoding="utf-8")
    (consumer / "moon.mod").write_text(f'name = "acceptance/consumer"\nimport {{ "wdgodghl/moonusd@{version}" }}\n', encoding="utf-8")
    (consumer / "moon.pkg").write_text('import { "wdgodghl/moonusd" }\npkgtype(kind: "executable")\n', encoding="utf-8")
    (consumer / "main.mbt").write_text('''///|
fn main {
  try {
    let layer = @moonusd.parse_layer("scene", "#usda 1.0\\ndef \\"A\\" (variants = { string lod = \\"high\\" }) { variantSet \\"lod\\" = { \\"high\\" { int x = 2 } } }")
    let store = @moonusd.LayerStore::new()
    store.add(layer)
    println(@moonusd.compose(store, "scene").attribute_value("/A", "x").unwrap().to_json().stringify())
  } catch { error => println(error.to_string()) }
}
''', encoding="utf-8")
    subprocess.run(["moon", "check", "--target", "all", "--deny-warn"], cwd=consumer, check=True)
    for target in ("wasm-gc", "js", "native"):
        result = subprocess.run(["moon", "run", ".", "--target", target], cwd=consumer,
                                text=True, encoding="utf-8", capture_output=True, check=True)
        assert result.stdout.strip() == "2", (target, result.stdout, result.stderr)
print(f"PASS package {version}: archive boundaries and external consumer (wasm-gc/js/native)")
