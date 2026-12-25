///|
/// novel-ledger-checker CLI
/// 用法：moon run --target native cmd/main -- <小说txt路径> [禁词1,禁词2,...]
fn main {
  let args = @env.args()
  if args.length() < 2 {
    println(
      "用法: novel-ledger-checker <小说txt路径> [禁词1,禁词2,...]",
    )
    println("不给禁词时使用内置套话词表。")
    return
  }
  let path = args[1]
  let banned = if args.length() >= 3 {
    let out : Array[String] = []
    for v in args[2].split(",") {
      let w = v.to_owned()
      if w != "" {
        out.push(w)
      }
    }
    out
  } else {
    @lib.default_banned()
  }
  let text = @fs.read_file_to_string(path) catch {
    _ => {
      println("读不到文件：\{path}")
      return
    }
  }
  println(@lib.analyze(text, banned))
}
