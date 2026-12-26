///|
/// novel-ledger-checker CLI
/// 用法：moon run --target native cmd/main -- <小说txt路径> [禁词1,禁词2,...] [--names 人物1,人物2,...] [--md|--json]
fn split_csv(s : String) -> Array[String] {
  let out : Array[String] = []
  for v in s.split(",") {
    let w = v.to_owned()
    if w != "" {
      out.push(w)
    }
  }
  out
}

///|
fn main {
  let args = @env.args()
  let mut path = ""
  let mut banned : Array[String] = []
  let mut names : Array[String] = []
  let mut md = false
  let mut json = false
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--json" {
      json = true
      i = i + 1
    } else if a == "--md" {
      md = true
      i = i + 1
    } else if a == "--names" && i + 1 < args.length() {
      names = split_csv(args[i + 1])
      i = i + 2
    } else if path == "" {
      path = a
      i = i + 1
    } else if banned.length() == 0 {
      banned = split_csv(a)
      i = i + 1
    } else {
      i = i + 1
    }
  }
  if path == "" {
    println(
      "用法: novel-ledger-checker <小说txt路径> [禁词1,禁词2,...] [--names 人物1,人物2,...] [--md|--json]",
    )
    println("不给禁词时使用内置套话词表。")
    return
  }
  if banned.length() == 0 {
    banned = @lib.default_banned()
  }
  let text = @fs.read_file_to_string(path) catch {
    _ => {
      println("读不到文件：\{path}")
      return
    }
  }
  if json {
    println(@lib.analyze_json(text, banned))
  } else if md {
    println(@lib.analyze_md(text, banned))
  } else {
    println(@lib.analyze(text, banned))
  }
  if names.length() > 0 {
    println(@lib.character_stats(text, names))
  }
}
