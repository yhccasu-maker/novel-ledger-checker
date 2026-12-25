///|
/// novel-ledger-checker: 中文长篇小说账本与文本机检核心库。
/// 输入整本 txt 文本，输出验收报告（纯文本）。

///|
pub struct Chapter {
  no : Int32
  title : String
  han : Int32
  chars : Int32
  start_line : Int32
}

///|
pub fn is_han(c : Char) -> Bool {
  let v = c.to_int()
  v >= 0x4E00 && v <= 0x9FFF
}

///|
pub fn count_han(s : String) -> Int32 {
  let mut n = 0
  for c in s {
    if is_han(c) {
      n = n + 1
    }
  }
  n
}

///|
fn cn_digit(c : Char) -> Int32 {
  match c {
    '零' => 0
    '一' => 1
    '二' | '两' => 2
    '三' => 3
    '四' => 4
    '五' => 5
    '六' => 6
    '七' => 7
    '八' => 8
    '九' => 9
    _ => -1
  }
}

///|
fn cn_unit(c : Char) -> Int32 {
  match c {
    '十' => 10
    '百' => 100
    '千' => 1000
    '万' => 10000
    _ => 0
  }
}

///|
/// 解析中文数字（一百二十三 -> 123），失败返回 -1。
pub fn parse_cn_number(s : String) -> Int32 {
  let mut total = 0
  let mut pending = -1
  let mut seen = false
  for c in s {
    let d = cn_digit(c)
    let u = cn_unit(c)
    if d >= 0 {
      pending = d
      seen = true
    } else if u > 0 {
      let base = if pending < 0 { 1 } else { pending }
      total = total + base * u
      pending = -1
      seen = true
    } else {
      return -1
    }
  }
  if !seen {
    return -1
  }
  if pending > 0 {
    total = total + pending
  }
  total
}

///|
fn is_space(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r' || c.to_int() == 0x3000
}

///|
pub fn trim_line(s : String) -> String {
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  let mut lo = 0
  let mut hi = chars.length()
  while lo < hi && is_space(chars[lo]) {
    lo = lo + 1
  }
  while hi > lo && is_space(chars[hi - 1]) {
    hi = hi - 1
  }
  let b = StringBuilder()
  for i in lo..<hi {
    b.write_char(chars[i])
  }
  b.to_string()
}

///|
/// 解析章标题行：第12章《标题》/ 第十二章 标题。成功返回 (章号, 标题)。
pub fn parse_heading(line : String) -> (Int32, String)? {
  let s = trim_line(line)
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  if chars.length() < 3 || chars[0] != '第' {
    return None
  }
  // 找「章」的位置（前 8 个字符内）
  let mut zhang = -1
  let limit = if chars.length() < 9 { chars.length() } else { 9 }
  for i in 1..<limit {
    if chars[i] == '章' {
      zhang = i
      break
    }
  }
  if zhang <= 1 {
    return None
  }
  let num_b = StringBuilder()
  for i in 1..<zhang {
    num_b.write_char(chars[i])
  }
  let num_s = num_b.to_string()
  // 阿拉伯数字或中文数字
  let mut no = -1
  let mut all_digit = true
  let mut acc = 0
  for c in num_s {
    let v = c.to_int()
    if v >= 48 && v <= 57 {
      acc = acc * 10 + (v - 48)
    } else {
      all_digit = false
    }
  }
  if all_digit {
    no = acc
  } else {
    no = parse_cn_number(num_s)
  }
  if no <= 0 {
    return None
  }
  let title_b = StringBuilder()
  for i in (zhang + 1)..<chars.length() {
    let c = chars[i]
    if c != '《' && c != '》' && !is_space(c) {
      title_b.write_char(c)
    }
  }
  Some((no, title_b.to_string()))
}

///|
fn normalize_para(s : String) -> String {
  let b = StringBuilder()
  for c in s {
    if !is_space(c) {
      b.write_char(c)
    }
  }
  b.to_string()
}

///|
fn find_all(hay : String, needle : String) -> Array[Int32] {
  let h : Array[Char] = []
  for c in hay {
    h.push(c)
  }
  let n : Array[Char] = []
  for c in needle {
    n.push(c)
  }
  let out : Array[Int32] = []
  if n.length() == 0 || h.length() < n.length() {
    return out
  }
  for i in 0..<=(h.length() - n.length()) {
    let mut ok = true
    for j in 0..<n.length() {
      if h[i + j] != n[j] {
        ok = false
        break
      }
    }
    if ok {
      out.push(i)
    }
  }
  out
}

///|
fn is_money_unit(c : Char) -> Bool {
  c == '两' ||
  c == '元' ||
  c == '块' ||
  c == '文' ||
  c == '贯' ||
  c == '吊'
}

///|
fn is_number_char(c : Char) -> Bool {
  let v = c.to_int()
  (v >= 48 && v <= 57) || cn_digit(c) >= 0 || cn_unit(c) > 0
}

///|
/// 从一行中提取金额表述，如「三十两」「10元」「一百块」。
pub fn extract_money(line : String) -> Array[String] {
  let chars : Array[Char] = []
  for c in line {
    chars.push(c)
  }
  let out : Array[String] = []
  for i in 0..<chars.length() {
    if is_money_unit(chars[i]) && i > 0 {
      // 「两」作量词（两个人）不算金额：前字须是数字
      let mut j = i - 1
      let mut has = false
      while j >= 0 && is_number_char(chars[j]) {
        has = true
        j = j - 1
      }
      if has {
        let b = StringBuilder()
        for k in (j + 1)..<=i {
          b.write_char(chars[k])
        }
        out.push(b.to_string())
      }
    }
  }
  out
}

///|
pub fn default_banned() -> Array[String] {
  [
    "不禁", "竟然", "仿佛", "宛如", "嘴角勾起", "眼中闪过", "心中一震",
    "倒吸一口凉气", "空气仿佛凝固", "时间仿佛静止", "不由自主",
    "情不自禁", "与此同时", "值得一提的是", "总而言之", "毫无疑问",
  ]
}

///|
/// 主入口：整本机检，返回验收报告文本。
pub fn analyze(text : String, banned : Array[String]) -> String {
  let lines : Array[String] = []
  for v in text.split("\n") {
    lines.push(v.to_owned())
  }
  // 章节切分
  let chapters : Array[Chapter] = []
  let mut cur_no = 0
  let mut cur_title = ""
  let mut cur_han = 0
  let mut cur_chars = 0
  let mut cur_start = 0
  let mut in_chapter = false
  let para_map : Map[String, Array[Int32]] = Map([])
  let banned_hits : Array[String] = []
  let money_count : Map[String, Int32] = Map([])
  let money_lines : Array[String] = []
  for idx in 0..<lines.length() {
    let line = lines[idx]
    let lno = idx + 1
    match parse_heading(line) {
      Some((no, title)) => {
        if in_chapter {
          chapters.push({
            no: cur_no,
            title: cur_title,
            han: cur_han,
            chars: cur_chars,
            start_line: cur_start,
          })
        }
        cur_no = no
        cur_title = title
        cur_han = 0
        cur_chars = 0
        cur_start = lno
        in_chapter = true
      }
      None =>
        if in_chapter {
          cur_han = cur_han + count_han(line)
          cur_chars = cur_chars + line.length()
        }
    }
    // 重复段落（归一化后完全相同，汉字>=10 才计）
    let norm = normalize_para(line)
    if count_han(norm) >= 10 {
      match para_map.get(norm) {
        Some(arr) => arr.push(lno)
        None => para_map[norm] = [lno]
      }
    }
    // 禁词
    for w in banned {
      let hits = find_all(line, w)
      for pos in hits {
        banned_hits.push("第\{lno}行 第\{pos + 1}字 「\{w}」")
      }
    }
    // 金额
    for m in extract_money(line) {
      let c = money_count.get(m).unwrap_or(0)
      money_count[m] = c + 1
      if money_lines.length() < 60 {
        money_lines.push("第\{lno}行 \{m}")
      }
    }
  }
  if in_chapter {
    chapters.push({
      no: cur_no,
      title: cur_title,
      han: cur_han,
      chars: cur_chars,
      start_line: cur_start,
    })
  }
  // 汇总
  let b = StringBuilder()
  b.write_string("==== 小说账本机检报告 ====\n")
  let mut total_han = 0
  for ch in chapters {
    total_han = total_han + ch.han
  }
  b.write_string(
    "总行数 \{lines.length()}，章节数 \{chapters.length()}，正文总汉字 \{total_han}\n\n",
  )
  b.write_string("-- 逐章字数 --\n")
  for ch in chapters {
    b.write_string(
      "第\{ch.no}章《\{ch.title}》 汉字\{ch.han} 字符\{ch.chars}（起始行\{ch.start_line}）\n",
    )
  }
  // 章号连续性 / 重复 / 重名
  b.write_string("\n-- 章号与标题检查 --\n")
  let seen_no : Map[Int32, Int32] = Map([])
  let seen_title : Map[String, Int32] = Map([])
  let mut max_no = 0
  for ch in chapters {
    if ch.no > max_no {
      max_no = ch.no
    }
    let c = seen_no.get(ch.no).unwrap_or(0)
    seen_no[ch.no] = c + 1
    if ch.title != "" {
      let t = seen_title.get(ch.title).unwrap_or(0)
      seen_title[ch.title] = t + 1
    }
  }
  let mut problems = 0
  for n in 1..<=max_no {
    match seen_no.get(n) {
      None => {
        b.write_string("缺章：第\{n}章\n")
        problems = problems + 1
      }
      Some(c) =>
        if c > 1 {
          b.write_string("章号重复：第\{n}章出现\{c}次\n")
          problems = problems + 1
        }
    }
  }
  for ch in chapters {
    if ch.title != "" && seen_title.get(ch.title).unwrap_or(0) > 1 {
      b.write_string("标题重名：《\{ch.title}》（第\{ch.no}章）\n")
      problems = problems + 1
    }
  }
  if problems == 0 {
    b.write_string("章号连续、无重复、标题无重名。\n")
  }
  // 重复段落
  b.write_string(
    "\n-- 重复段落（归一化完全相同，汉字>=10）--\n",
  )
  let mut dup_count = 0
  for para, lines_at in para_map {
    if lines_at.length() > 1 {
      dup_count = dup_count + 1
      let mut where_s = ""
      for w in lines_at {
        where_s = where_s + " \{w}"
      }
      let preview = if para.length() > 40 {
        para[:40].to_owned() + "……"
      } else {
        para
      }
      b.write_string(
        "出现\{lines_at.length()}次（行\{where_s}）：\{preview}\n",
      )
    }
  }
  if dup_count == 0 {
    b.write_string("无重复段落。\n")
  }
  // 禁词
  b.write_string(
    "\n-- 禁词/套话命中（共\{banned_hits.length()}处）--\n",
  )
  for h in banned_hits {
    b.write_string(h + "\n")
  }
  if banned_hits.length() == 0 {
    b.write_string("无命中。\n")
  }
  // 金额清单
  b.write_string("\n-- 金额表述核对清单 --\n")
  for m, c in money_count {
    b.write_string("\{m}：\{c}次\n")
  }
  b.write_string("出现位置（前60处）：\n")
  for ml in money_lines {
    b.write_string(ml + "\n")
  }
  b.to_string()
}
