///|
/// novel-ledger-checker CLI
/// 用法：moon run --target native cmd/main -- <小说txt路径> [禁词1,禁词2,...] [--names 人物1,人物2,...] [--md|--json] [--min 汉字下限] [--banned-file 词表文件]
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
  for a in args {
    if a == "--help" || a == "-h" {
      println(@lib.usage_text())
      return
    }
    if a == "--version" || a == "-V" {
      println("novel-ledger-checker " + @lib.VERSION)
      return
    }
  }
  let mut path = ""
  let mut banned : Array[String] = []
  let mut names : Array[String] = []
  let mut md = false
  let mut json = false
  let mut min_han = 0
  let mut banned_file = ""
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--banned-file" && i + 1 < args.length() {
      banned_file = args[i + 1]
      i = i + 2
    } else if a == "--min" && i + 1 < args.length() {
      min_han = @lib.parse_nonneg_int(args[i + 1])
      if min_han < 0 {
        println("--min 需要非负整数，如 --min 8000")
        @env.exit(2)
      }
      i = i + 2
    } else if a == "--json" {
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
    println(@lib.usage_text())
    @env.exit(2)
  }
  if banned.length() == 0 {
    banned = @lib.default_banned()
  }
  if banned_file != "" {
    let content = @fs.read_file_to_string(banned_file) catch {
      _ => {
        println("读不到禁词表文件：\{banned_file}")
        @env.exit(2)
      }
    }
    banned = @lib.merge_banned(banned, @lib.parse_banned_list(content))
  }
  let text = @fs.read_file_to_string(path) catch {
    _ => {
      println("读不到文件：\{path}")
      @env.exit(2)
    }
  }
  if json {
    println(@lib.analyze_json_with(text, banned, min_han))
  } else if md {
    println(@lib.analyze_md_with(text, banned, min_han))
  } else {
    println(@lib.analyze_with(text, banned, min_han))
  }
  if names.length() > 0 {
    println(@lib.character_stats(text, names))
  }
  let problems = @lib.problem_count(@lib.collect(text, banned), min_han)
  if problems > 0 {
    @env.exit(1)
  }
}
