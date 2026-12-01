"""Compare locally authored scenes and flattened output against OpenUSD 26.11."""
import json
import math
from pathlib import Path
import subprocess
import tempfile

from pxr import Sdf, Usd

ROOT = Path(__file__).resolve().parents[1]


def plain(value):
    if value is None or isinstance(value, (str, bool, int, float)):
        return value
    if isinstance(value, Sdf.AssetPath):
        return value.path
    if isinstance(value, dict):
        return {key: plain(item) for key, item in value.items()}
    return [plain(item) for item in value]


def inspect(stage, queries):
    prims = []
    for prim in stage.TraverseAll():
        attributes = {}
        for attr in prim.GetAuthoredAttributes():
            attributes[attr.GetName()] = {
                "type": str(attr.GetTypeName()),
                "metadata": {name: plain(attr.GetMetadata(key)) for name, key in
                             (("interpolation", "interpolation"), ("doc", "documentation"))
                             if attr.HasAuthoredMetadata(key)},
                "default": plain(attr.Get()),
                "timeSamples": [[t, plain(attr.Get(t))] for t in attr.GetTimeSamples()],
            }
        prims.append({
            "path": str(prim.GetPath()), "type": prim.GetTypeName(),
            "attributes": attributes,
            "metadata": {name: plain(prim.GetMetadata(key)) for name, key in
                         (("doc", "documentation"), ("kind", "kind"), ("customData", "customData"),
                          ("active", "active"), ("hidden", "hidden"), ("instanceable", "instanceable"))
                         if prim.HasAuthoredMetadata(key)},
            "relationships": {rel.GetName(): [str(t) for t in rel.GetTargets()]
                              for rel in prim.GetAuthoredRelationships()},
        })
    values = []
    for query in queries:
        stage.SetInterpolationType(Usd.InterpolationTypeHeld if query.get("interpolation") == "held"
                                   else Usd.InterpolationTypeLinear)
        attr = stage.GetPrimAtPath(query["prim"]).GetAttribute(query["attribute"])
        values.append(plain(attr.Get(query["time"]) if "time" in query else attr.Get()))
    root = stage.GetRootLayer().pseudoRoot
    metadata = {name: plain(root.GetInfo(key)) for name, key in
                (("doc", "documentation"), ("defaultPrim", "defaultPrim"), ("upAxis", "upAxis"),
                 ("customLayerData", "customLayerData"), ("metersPerUnit", "metersPerUnit"),
                 ("startTimeCode", "startTimeCode"), ("endTimeCode", "endTimeCode"),
                 ("timeCodesPerSecond", "timeCodesPerSecond"), ("framesPerSecond", "framesPerSecond"))
                if root.HasInfo(key)}
    return {"prims": sorted(prims, key=lambda p: p["path"]), "metadata": metadata, "queries": values}


def equal(actual, expected, location="result"):
    if isinstance(actual, bool):
        assert isinstance(expected, bool) and actual == expected, (location, actual, expected)
    elif isinstance(actual, int) and isinstance(expected, int) and not isinstance(expected, bool):
        assert actual == expected, (location, actual, expected)
    elif isinstance(actual, (int, float)):
        assert isinstance(expected, (int, float)) and not isinstance(expected, bool) and math.isclose(actual, expected, rel_tol=1e-6, abs_tol=1e-6), (location, actual, expected)
    elif isinstance(actual, dict):
        assert actual.keys() == expected.keys(), (location, actual.keys(), expected.keys())
        for key in actual:
            equal(actual[key], expected[key], f"{location}.{key}")
    elif isinstance(actual, list):
        assert len(actual) == len(expected), (location, actual, expected)
        for i, (a, b) in enumerate(zip(actual, expected)):
            equal(a, b, f"{location}[{i}]")
    else:
        assert actual == expected, (location, actual, expected)


def verify(bundle_path):
    bundle = json.loads(bundle_path.read_text(encoding="utf-8"))
    process = subprocess.run(["node", "tools/inspect-bundle.mjs", str(bundle_path)],
                             cwd=ROOT, text=True, encoding="utf-8", capture_output=True, check=True)
    moon = json.loads(process.stdout)
    assert "error" not in moon, moon
    flattened = moon.pop("usda")
    with tempfile.TemporaryDirectory(prefix="moonusd-oracle-") as directory:
        directory = Path(directory)
        for identifier, source in bundle["layers"].items():
            path = directory / identifier
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(source, encoding="utf-8")
        stage = Usd.Stage.Open(str(directory / bundle["root"]))
        assert stage, bundle_path
        equal(moon, inspect(stage, bundle.get("queries", [])), bundle_path.name)
        layer = Sdf.Layer.CreateAnonymous("flattened.usda")
        assert layer.ImportFromString(flattened)
        reopened = Usd.Stage.Open(layer)
        equal(moon, inspect(reopened, bundle.get("queries", [])), bundle_path.name + ".flattened")
    print(f"PASS {bundle_path.relative_to(ROOT)} (composition + flattened export)")


def verify_generated_mesh():
    generated = subprocess.run(["node", "_build/js/release/build/cmd/mesh/mesh.js"], cwd=ROOT,
                               text=True, encoding="utf-8", capture_output=True, check=True).stdout
    layer = Sdf.Layer.CreateAnonymous("generated.usda")
    assert layer.ImportFromString(generated)
    stage = Usd.Stage.Open(layer)
    mesh = stage.GetPrimAtPath("/Triangle")
    assert mesh.GetTypeName() == "Mesh"
    assert plain(mesh.GetAttribute("points").Get()) == [[0, 0, 0], [1, 0, 0], [0, 1, 0]]
    assert plain(mesh.GetAttribute("faceVertexCounts").Get()) == [3]
    assert plain(mesh.GetAttribute("faceVertexIndices").Get()) == [0, 1, 2]
    assert mesh.GetAttribute("primvars:displayColor").GetMetadata("interpolation") == "constant"
    assert stage.GetMetadata("metersPerUnit") == 1
    assert stage.GetMetadata("upAxis") == "Y"
    print("PASS programmatic MoonBit mesh -> USDA -> OpenUSD")


if __name__ == "__main__":
    assert Usd.GetVersion() == (0, 26, 11), Usd.GetVersion()
    fixtures = sorted((ROOT / "examples").glob("*.json")) + sorted((ROOT / "tests/fixtures").glob("*.json"))
    for fixture in fixtures:
        verify(fixture)
    assert len(fixtures) >= 24, "acceptance baseline requires at least 24 independent scene bundles"
    verify_generated_mesh()
    print(f"OpenUSD 26.11: {len(fixtures)} scene bundles verified")
