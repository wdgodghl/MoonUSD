///|
fn child_index(layer : Layer) -> Map[String, Array[String]] {
  let children : Map[String, Array[String]] = Map([])
  for path in layer.prim_paths() {
    let parent = layer.prims[path].path.parent().unwrap().text
    match children.get(parent) {
      Some(paths) => paths.push(path)
      None => children[parent] = [path]
    }
  }
  children
}
