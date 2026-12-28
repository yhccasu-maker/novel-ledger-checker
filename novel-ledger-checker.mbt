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
/// 段落的字符二元组集合（去重）：近似重复检测的指纹。
/// 改几个字、增删短语只影响局部二元组，整体集合仍高度重合；
/// 与逐字对位比较不同，插入/删除造成的错位不会让相似度崩掉。
fn bigram_set(s : String) -> Map[String, Bool] {
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  let out : Map[String, Bool] = Map([])
  if chars.length() < 2 {
    return out
  }
  for i in 0..<(chars.length() - 1) {
    let b = StringBuilder()
    b.write_char(chars[i])
    b.write_char(chars[i + 1])
    out[b.to_string()] = true
  }
  out
}

///|
/// 两个二元组集合的 Dice 相似度百分比（整数，0..=100）：
/// 2*交集 / (|A|+|B|)。任一为空时返回 0。
fn dice_percent(
  a : Map[String, Bool],
  a_count : Int32,
  b : Map[String, Bool],
  b_count : Int32,
) -> Int32 {
  if a_count == 0 || b_count == 0 {
    return 0
  }
  let mut inter = 0
  for bg, _v in a {
    match b.get(bg) {
      Some(_) => inter = inter + 1
      None => ()
    }
  }
  200 * inter / (a_count + b_count)
}

///|
/// 两段文字的近似重复相似度百分比（0..=100）：
/// 先去空白归一化，再按字符二元组集合算 Dice 系数。
/// 完全相同为 100；改几个字的复制通常在 80 以上；
/// 无关段落一般远低于 80。供编辑部单段比对与测试使用。
pub fn para_similarity_percent(a : String, b : String) -> Int32 {
  let na = normalize_para(a)
  let nb = normalize_para(b)
  if na == nb {
    return 100
  }
  let set_a = bigram_set(na)
  let set_b = bigram_set(nb)
  let mut count_a = 0
  for _bg, _v in set_a {
    count_a = count_a + 1
  }
  let mut count_b = 0
  for _bg, _v in set_b {
    count_b = count_b + 1
  }
  dice_percent(set_a, count_a, set_b, count_b)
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
/// 从一行中提取金额表述及起始位置，如「三十两」「10元」「一百块」。
pub fn extract_money_at(line : String) -> Array[(String, Int32)] {
  let chars : Array[Char] = []
  for c in line {
    chars.push(c)
  }
  let out : Array[(String, Int32)] = []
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
        out.push((b.to_string(), j + 1))
      }
    }
  }
  out
}

///|
pub fn extract_money(line : String) -> Array[String] {
  let out : Array[String] = []
  for pair in extract_money_at(line) {
    out.push(pair.0)
  }
  out
}

///|
/// 解析金额表述的数值与单位：「三十两」-> (30, "两")，「10元」-> (10, "元")。
/// 无法解析数值时返回 (-1, 单位)。
pub fn parse_money_value(m : String) -> (Int32, String) {
  let chars : Array[Char] = []
  for c in m {
    chars.push(c)
  }
  if chars.length() < 2 {
    return (-1, m)
  }
  let unit = chars[chars.length() - 1].to_string()
  let num_b = StringBuilder()
  for i in 0..<(chars.length() - 1) {
    num_b.write_char(chars[i])
  }
  let num_s = num_b.to_string()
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
    (acc, unit)
  } else {
    (parse_cn_number(num_s), unit)
  }
}

///|
/// 按金额前 8 字内的最近关键词分类：欠/借/赊/认下=欠账，还/付/偿=已还，余/剩=余额。
/// 返回 "debt" / "paid" / "remain" / ""（无语境）。
fn money_context(line : String, pos : Int32) -> String {
  let chars : Array[Char] = []
  for c in line {
    chars.push(c)
  }
  let lo = if pos > 8 { pos - 8 } else { 0 }
  let b = StringBuilder()
  for i in lo..<pos {
    b.write_char(chars[i])
  }
  let window = b.to_string()
  let keywords : Array[(String, String)] = [
    ("欠", "debt"),
    ("借", "debt"),
    ("赊", "debt"),
    ("认下", "debt"),
    ("还", "paid"),
    ("付", "paid"),
    ("偿", "paid"),
    ("余", "remain"),
    ("剩", "remain"),
  ]
  let mut best_at = -1
  let mut best = ""
  for pair in keywords {
    let (kw, kind) = pair
    for at in find_all(window, kw) {
      if at > best_at {
        best_at = at
        best = kind
      }
    }
  }
  best
}

///|
/// 金额自动对账：按单位汇总欠/还/余，勾稽「欠 - 还 = 余」，
/// 不一致时提示人工核对（语境分类为启发式，不下定论）。
pub fn money_reconcile(text : String) -> String {
  let totals : Map[String, Int32] = Map([])
  let units : Array[String] = []
  for v in text.split("\n") {
    let line = v.to_owned()
    for pair in extract_money_at(line) {
      let (m, pos) = pair
      let kind = money_context(line, pos)
      if kind != "" {
        let (value, unit) = parse_money_value(m)
        if value >= 0 {
          if !units.contains(unit) {
            units.push(unit)
          }
          let key = kind + "|" + unit
          totals[key] = totals.get(key).unwrap_or(0) + value
        }
      }
    }
  }
  let b = StringBuilder()
  b.write_string("\n-- 金额自动对账（欠/还/余勾稽）--\n")
  if units.length() == 0 {
    b.write_string("未识别到带欠/还/余语境的金额。\n")
    return b.to_string()
  }
  for unit in units {
    let debt = totals.get("debt|" + unit).unwrap_or(0)
    let paid = totals.get("paid|" + unit).unwrap_or(0)
    let remain = totals.get("remain|" + unit).unwrap_or(0)
    b.write_string("单位「\{unit}」：欠\{debt} 还\{paid} 余\{remain}")
    if debt > 0 && remain > 0 {
      if debt - paid == remain {
        b.write_string("，勾稽一致（欠-还=余）。\n")
      } else {
        b.write_string(
          "，欠-还=\{debt - paid} 与余\{remain}不一致，请人工核对账本。\n",
        )
      }
    } else {
      b.write_string("（欠或余缺失，仅汇总）。\n")
    }
  }
  b.to_string()
}

///|
/// 人物出场统计：给定人物名列表，统计每人总出现次数与出场章节。
/// 长篇连载中查人物是否被写丢、戏份是否断档。
pub fn character_stats(text : String, names : Array[String]) -> String {
  let totals : Array[Int32] = []
  let per_chapter : Array[Map[Int32, Int32]] = []
  for _ in names {
    totals.push(0)
    per_chapter.push(Map([]))
  }
  let mut cur_no = 0
  for v in text.split("\n") {
    let line = v.to_owned()
    match parse_heading(line) {
      Some((no, _title)) => cur_no = no
      None => ()
    }
    for i in 0..<names.length() {
      let hits = find_all(line, names[i]).length()
      if hits > 0 {
        totals[i] = totals[i] + hits
        let m = per_chapter[i]
        m[cur_no] = m.get(cur_no).unwrap_or(0) + hits
      }
    }
  }
  let b = StringBuilder()
  b.write_string("\n-- 人物出场统计 --\n")
  for i in 0..<names.length() {
    if totals[i] == 0 {
      b.write_string(
        "\{names[i]}：未出场（0次），请确认是否被写丢。\n",
      )
    } else {
      b.write_string("\{names[i]}：共\{totals[i]}次，出场：")
      // 章号升序输出
      let nos : Array[Int32] = []
      for no, _c in per_chapter[i] {
        nos.push(no)
      }
      nos.sort()
      for no in nos {
        let c = per_chapter[i].get(no).unwrap_or(0)
        if no == 0 {
          b.write_string(" 章外(\{c})")
        } else {
          b.write_string(" 第\{no}章(\{c})")
        }
      }
      b.write_string("\n")
    }
  }
  b.to_string()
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
/// 结构化机检结果：文本/Markdown/JSON 三种报告共用同一份数据，
/// 保证不同输出格式口径一致。
pub struct ReportData {
  total_lines : Int32
  total_han : Int32
  chapters : Array[Chapter]
  problems : Array[String]
  dup_reports : Array[String]
  near_dup_reports : Array[String]
  banned_hits : Array[String]
  money_entries : Array[(String, Int32)]
  money_lines : Array[String]
  reconcile : String
}

///|
/// 整本机检，返回结构化结果。
pub fn collect(text : String, banned : Array[String]) -> ReportData {
  let lines : Array[String] = []
  for v in text.split("\n") {
    lines.push(v.to_owned())
  }
  let chapters : Array[Chapter] = []
  let mut cur_no = 0
  let mut cur_title = ""
  let mut cur_han = 0
  let mut cur_chars = 0
  let mut cur_start = 0
  let mut in_chapter = false
  let para_map : Map[String, Array[Int32]] = Map([])
  let para_order : Array[String] = []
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
    let norm = normalize_para(line)
    if count_han(norm) >= 10 {
      match para_map.get(norm) {
        Some(arr) => arr.push(lno)
        None => {
          para_map[norm] = [lno]
          para_order.push(norm)
        }
      }
    }
    for w in banned {
      for pos in find_all(line, w) {
        banned_hits.push("第\{lno}行 第\{pos + 1}字 「\{w}」")
      }
    }
    for m in extract_money(line) {
      money_count[m] = money_count.get(m).unwrap_or(0) + 1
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
  let mut total_han = 0
  for ch in chapters {
    total_han = total_han + ch.han
  }
  // 章号连续性 / 重复 / 重名
  let problems : Array[String] = []
  let seen_no : Map[Int32, Int32] = Map([])
  let seen_title : Map[String, Int32] = Map([])
  let mut max_no = 0
  for ch in chapters {
    if ch.no > max_no {
      max_no = ch.no
    }
    seen_no[ch.no] = seen_no.get(ch.no).unwrap_or(0) + 1
    if ch.title != "" {
      seen_title[ch.title] = seen_title.get(ch.title).unwrap_or(0) + 1
    }
  }
  for n in 1..<=max_no {
    match seen_no.get(n) {
      None => problems.push("缺章：第\{n}章")
      Some(c) =>
        if c > 1 {
          problems.push("章号重复：第\{n}章出现\{c}次")
        }
    }
  }
  for ch in chapters {
    if ch.title != "" && seen_title.get(ch.title).unwrap_or(0) > 1 {
      problems.push("标题重名：《\{ch.title}》（第\{ch.no}章）")
    }
  }
  // 重复段落
  let dup_reports : Array[String] = []
  for para, lines_at in para_map {
    if lines_at.length() > 1 {
      let mut where_s = ""
      for w in lines_at {
        where_s = where_s + " \{w}"
      }
      let preview = if para.length() > 40 {
        para[:40].to_owned() + "……"
      } else {
        para
      }
      dup_reports.push(
        "出现\{lines_at.length()}次（行\{where_s}）：\{preview}",
      )
    }
  }
  // 近似重复段落：改几个字的复制，完全相同检测抓不到。
  // 只看汉字>=20 的段落（短句/口头禅不误报），相似度阈值 80%。
  // 候选对不做整本两两硬比：先用低频二元组倒排索引找共享
  // 至少 3 个低频二元组的段落对，再对候选对算精确 Dice 相似度。
  // 高频二元组（出现在 >20 段中，如常用搭配）不进索引，
  // 避免整本规模下候选对爆炸；完全相同的段落已在上面报过，
  // 这里按归一化文本去重后比对，不重复报。
  let cand_norms : Array[String] = []
  let cand_lines : Array[Int32] = []
  let cand_sets : Array[Map[String, Bool]] = []
  let cand_counts : Array[Int32] = []
  for norm in para_order {
    if count_han(norm) >= 20 {
      cand_norms.push(norm)
      let at = para_map.get(norm).unwrap_or([0])
      cand_lines.push(at[0])
      let set = bigram_set(norm)
      let mut cnt = 0
      for _bg, _v in set {
        cnt = cnt + 1
      }
      cand_sets.push(set)
      cand_counts.push(cnt)
    }
  }
  let bigram_df : Map[String, Int32] = Map([])
  for set in cand_sets {
    for bg, _v in set {
      bigram_df[bg] = bigram_df.get(bg).unwrap_or(0) + 1
    }
  }
  let posting : Map[String, Array[Int32]] = Map([])
  for i in 0..<cand_sets.length() {
    for bg, _v in cand_sets[i] {
      if bigram_df.get(bg).unwrap_or(0) <= 20 {
        match posting.get(bg) {
          Some(arr) => arr.push(i)
          None => posting[bg] = [i]
        }
      }
    }
  }
  let shared_count : Map[String, Int32] = Map([])
  let cand_pairs : Array[(Int32, Int32)] = []
  for i in 0..<cand_sets.length() {
    for bg, _v in cand_sets[i] {
      if bigram_df.get(bg).unwrap_or(0) <= 20 {
        match posting.get(bg) {
          Some(arr) => {
            for j in arr {
              if j > i {
                let key = "\{i}|\{j}"
                let c = shared_count.get(key).unwrap_or(0) + 1
                shared_count[key] = c
                if c == 1 {
                  cand_pairs.push((i, j))
                }
              }
            }
          }
          None => ()
        }
      }
    }
  }
  let near_dup_reports : Array[String] = []
  for pair in cand_pairs {
    let (i, j) = pair
    let len_i = cand_norms[i].length()
    let len_j = cand_norms[j].length()
    let max_len = if len_i > len_j { len_i } else { len_j }
    let diff_len = if len_i > len_j { len_i - len_j } else { len_j - len_i }
    let shared = shared_count.get("\{i}|\{j}").unwrap_or(0)
    // 长度差超过 20% 的不算整段复制（多半是摘句引用），跳过
    if shared >= 3 && diff_len * 5 <= max_len &&
      near_dup_reports.length() < 100 {
      let percent = dice_percent(
        cand_sets[i],
        cand_counts[i],
        cand_sets[j],
        cand_counts[j],
      )
      if percent >= 80 {
        let preview = if cand_norms[i].length() > 40 {
          cand_norms[i][:40].to_owned() + "……"
        } else {
          cand_norms[i]
        }
        near_dup_reports.push(
          "行\{cand_lines[i]} 与行\{cand_lines[j]} 相似度\{percent}%：\{preview}",
        )
      }
    }
  }
  let money_entries : Array[(String, Int32)] = []
  for m, c in money_count {
    money_entries.push((m, c))
  }
  {
    total_lines: lines.length(),
    total_han,
    chapters,
    problems,
    dup_reports,
    near_dup_reports,
    banned_hits,
    money_entries,
    money_lines,
    reconcile: money_reconcile(text),
  }
}

///|
/// 纯文本验收报告。
pub fn render_text(r : ReportData) -> String {
  render_text_with(r, 0)
}

///|
/// 纯文本报告，min_han>0 时附章节字数下限警告。
pub fn render_text_with(r : ReportData, min_han : Int32) -> String {
  let b = StringBuilder()
  b.write_string("==== 小说账本机检报告 ====\n")
  b.write_string(
    "总行数 \{r.total_lines}，章节数 \{r.chapters.length()}，正文总汉字 \{r.total_han}\n\n",
  )
  b.write_string("-- 逐章字数 --\n")
  for ch in r.chapters {
    b.write_string(
      "第\{ch.no}章《\{ch.title}》 汉字\{ch.han} 字符\{ch.chars}（起始行\{ch.start_line}）\n",
    )
  }
  b.write_string("\n-- 章号与标题检查 --\n")
  if r.problems.length() == 0 {
    b.write_string("章号连续、无重复、标题无重名。\n")
  }
  for prob in r.problems {
    b.write_string(prob + "\n")
  }
  b.write_string(
    "\n-- 重复段落（归一化完全相同，汉字>=10）--\n",
  )
  if r.dup_reports.length() == 0 {
    b.write_string("无重复段落。\n")
  }
  for d in r.dup_reports {
    b.write_string(d + "\n")
  }
  b.write_string(
    "\n-- 近似重复段落（汉字>=20，相似度>=80%，改字复制）--\n",
  )
  if r.near_dup_reports.length() == 0 {
    b.write_string("无近似重复段落。\n")
  }
  for d in r.near_dup_reports {
    b.write_string(d + "\n")
  }
  b.write_string(
    "\n-- 禁词/套话命中（共\{r.banned_hits.length()}处）--\n",
  )
  if r.banned_hits.length() == 0 {
    b.write_string("无命中。\n")
  }
  for h in r.banned_hits {
    b.write_string(h + "\n")
  }
  b.write_string("\n-- 金额表述核对清单 --\n")
  for pair in r.money_entries {
    b.write_string("\{pair.0}：\{pair.1}次\n")
  }
  b.write_string("出现位置（前60处）：\n")
  for ml in r.money_lines {
    b.write_string(ml + "\n")
  }
  b.write_string(r.reconcile)
  if min_han > 0 {
    let shorts = short_chapters(r, min_han)
    b.write_string("\n-- 章节字数下限警告（<\{min_han}汉字）--\n")
    if shorts.length() == 0 {
      b.write_string("全部章节达标。\n")
    }
    for sh in shorts {
      b.write_string(sh + "\n")
    }
  }
  b.to_string()
}

///|
/// 主入口：整本机检，返回纯文本验收报告。
pub fn analyze(text : String, banned : Array[String]) -> String {
  render_text(collect(text, banned))
}

///|
pub fn analyze_with(
  text : String,
  banned : Array[String],
  min_han : Int32,
) -> String {
  render_text_with(collect(text, banned), min_han)
}

///|
/// Markdown 验收报告：逐章字数与金额清单用表格，
/// 便于贴进编辑部文档/工单。
pub fn analyze_md(text : String, banned : Array[String]) -> String {
  analyze_md_with(text, banned, 0)
}

///|
pub fn analyze_md_with(
  text : String,
  banned : Array[String],
  min_han : Int32,
) -> String {
  let r = collect(text, banned)
  let b = StringBuilder()
  b.write_string("# 小说账本机检报告\n\n")
  b.write_string(
    "总行数 \{r.total_lines}，章节数 \{r.chapters.length()}，正文总汉字 \{r.total_han}。\n\n",
  )
  b.write_string("## 逐章字数\n\n")
  b.write_string("| 章 | 标题 | 汉字 | 字符 | 起始行 |\n")
  b.write_string("| --- | --- | ---: | ---: | ---: |\n")
  for ch in r.chapters {
    b.write_string(
      "| 第\{ch.no}章 | 《\{ch.title}》 | \{ch.han} | \{ch.chars} | \{ch.start_line} |\n",
    )
  }
  b.write_string("\n## 章号与标题检查\n\n")
  if r.problems.length() == 0 {
    b.write_string("- 章号连续、无重复、标题无重名。\n")
  }
  for prob in r.problems {
    b.write_string("- \{prob}\n")
  }
  b.write_string("\n## 重复段落\n\n")
  if r.dup_reports.length() == 0 {
    b.write_string("- 无重复段落。\n")
  }
  for d in r.dup_reports {
    b.write_string("- \{d}\n")
  }
  b.write_string("\n## 近似重复段落（汉字>=20，相似度>=80%）\n\n")
  if r.near_dup_reports.length() == 0 {
    b.write_string("- 无近似重复段落。\n")
  }
  for d in r.near_dup_reports {
    b.write_string("- \{d}\n")
  }
  b.write_string(
    "\n## 禁词/套话命中（共\{r.banned_hits.length()}处）\n\n",
  )
  if r.banned_hits.length() == 0 {
    b.write_string("- 无命中。\n")
  }
  for h in r.banned_hits {
    b.write_string("- \{h}\n")
  }
  b.write_string("\n## 金额表述核对清单\n\n")
  b.write_string("| 金额 | 次数 |\n| --- | ---: |\n")
  for pair in r.money_entries {
    b.write_string("| \{pair.0} | \{pair.1} |\n")
  }
  b.write_string("\n## 金额自动对账\n\n")
  for v in r.reconcile.split("\n") {
    let line = v.to_owned()
    if line != "" && !line.contains("金额自动对账（") {
      b.write_string("- \{line}\n")
    }
  }
  if min_han > 0 {
    let shorts = short_chapters(r, min_han)
    b.write_string("\n## 章节字数下限警告（<\{min_han}汉字）\n\n")
    if shorts.length() == 0 {
      b.write_string("- 全部章节达标。\n")
    }
    for sh in shorts {
      b.write_string("- \{sh}\n")
    }
  }
  b.to_string()
}

///|
/// JSON 字符串转义（引号、反斜杠、控制字符）。
pub fn json_escape(s : String) -> String {
  let b = StringBuilder()
  for c in s {
    match c {
      '"' => b.write_string("\\\"")
      '\\' => b.write_string("\\\\")
      '\n' => b.write_string("\\n")
      '\r' => b.write_string("\\r")
      '\t' => b.write_string("\\t")
      _ =>
        if c.to_int() < 0x20 {
          b.write_string("\\u00")
          let hex : Array[Char] = [
            '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd',
            'e', 'f',
          ]
          b.write_char(hex[c.to_int() / 16])
          b.write_char(hex[c.to_int() % 16])
        } else {
          b.write_char(c)
        }
    }
  }
  b.to_string()
}

///|
fn json_str_array(items : Array[String]) -> String {
  let b = StringBuilder()
  b.write_string("[")
  for i in 0..<items.length() {
    if i > 0 {
      b.write_string(", ")
    }
    b.write_string("\"" + json_escape(items[i]) + "\"")
  }
  b.write_string("]")
  b.to_string()
}

///|
/// JSON 验收报告：供脚本/CI 消费，字段与文本报告同源。
pub fn analyze_json(text : String, banned : Array[String]) -> String {
  analyze_json_with(text, banned, 0)
}

///|
pub fn analyze_json_with(
  text : String,
  banned : Array[String],
  min_han : Int32,
) -> String {
  let r = collect(text, banned)
  let b = StringBuilder()
  b.write_string("{\n")
  b.write_string("  \"total_lines\": \{r.total_lines},\n")
  b.write_string("  \"total_han\": \{r.total_han},\n")
  b.write_string("  \"chapters\": [")
  for i in 0..<r.chapters.length() {
    let ch = r.chapters[i]
    if i > 0 {
      b.write_string(", ")
    }
    b.write_string(
      "{\"no\": \{ch.no}, \"title\": \"\{json_escape(ch.title)}\", \"han\": \{ch.han}, \"chars\": \{ch.chars}, \"start_line\": \{ch.start_line}}",
    )
  }
  b.write_string("],\n")
  b.write_string("  \"problems\": \{json_str_array(r.problems)},\n")
  b.write_string("  \"dup_reports\": \{json_str_array(r.dup_reports)},\n")
  b.write_string(
    "  \"near_dup_reports\": \{json_str_array(r.near_dup_reports)},\n",
  )
  b.write_string("  \"banned_hits\": \{json_str_array(r.banned_hits)},\n")
  b.write_string("  \"money\": [")
  for i in 0..<r.money_entries.length() {
    let pair = r.money_entries[i]
    if i > 0 {
      b.write_string(", ")
    }
    b.write_string(
      "{\"amount\": \"\{json_escape(pair.0)}\", \"count\": \{pair.1}}",
    )
  }
  b.write_string("],\n")
  b.write_string("  \"reconcile\": \"\{json_escape(r.reconcile)}\",\n")
  b.write_string(
    "  \"short_chapters\": \{json_str_array(short_chapters(r, min_han))}\n",
  )
  b.write_string("}\n")
  b.to_string()
}

///|
/// 低于字数下限的章节清单（min_han<=0 时为空）。
/// 连载结构定死后（如大章8000汉字）逐章验收用。
pub fn short_chapters(r : ReportData, min_han : Int32) -> Array[String] {
  let out : Array[String] = []
  if min_han <= 0 {
    return out
  }
  for ch in r.chapters {
    if ch.han < min_han {
      out.push(
        "第\{ch.no}章《\{ch.title}》汉字\{ch.han}，低于下限\{min_han}，差\{min_han - ch.han}",
      )
    }
  }
  out
}

///|
/// 解析非负整数参数，失败返回 -1。
pub fn parse_nonneg_int(s : String) -> Int32 {
  if s == "" {
    return -1
  }
  let mut acc = 0
  for c in s {
    let v = c.to_int()
    if v < 48 || v > 57 {
      return -1
    }
    acc = acc * 10 + (v - 48)
  }
  acc
}

///|
/// 解析禁词表文件内容：一行一词，空行与 # 开头注释跳过，
/// 自动去首尾空白与重复。编辑部可维护自己的套话词表文件。
pub fn parse_banned_list(content : String) -> Array[String] {
  let out : Array[String] = []
  for v in content.split("\n") {
    let w = trim_line(v.to_owned())
    if w != "" && !w.has_prefix("#") && !out.contains(w) {
      out.push(w)
    }
  }
  out
}

///|
/// 合并两份禁词表并去重（保持先后顺序）。
pub fn merge_banned(a : Array[String], b : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for w in a {
    if !out.contains(w) {
      out.push(w)
    }
  }
  for w in b {
    if !out.contains(w) {
      out.push(w)
    }
  }
  out
}

///|
pub const VERSION : String = "0.3.0"

///|
/// CLI 帮助文本（与 README 用法保持一致）。
pub fn usage_text() -> String {
  "novel-ledger-checker " +
  VERSION +
  "：中文长篇小说账本与文本机检工具\n" +
  "用法: novel-ledger-checker <小说txt路径> [禁词1,禁词2,...] [选项]\n" +
  "选项:\n" +
  "  --names 人物1,人物2   人物出场统计（总次数与出场章节）\n" +
  "  --md                  Markdown 报告\n" +
  "  --json                JSON 报告（供脚本/CI）\n" +
  "  --min 汉字下限        标出低于下限的章节，如 --min 8000\n" +
  "  --banned-file 文件    加载禁词表（一行一词，# 为注释），与内置表合并\n" +
  "  --help                显示本帮助\n" +
  "  --version             显示版本\n" +
  "不给禁词时使用内置套话词表。\n" +
  "报告含近似重复段落检测（汉字>=20，相似度>=80%，改字复制也报）。\n" +
  "退出码: 0=无问题 1=检出问题 2=参数/文件错误"
}

///|
/// 问题总数：章号/标题问题 + 重复段落 + 近似重复段落 + 禁词命中
/// + 低于字数下限章节。CLI 据此决定退出码
/// （0=干净，1=检出问题，2=参数/文件错误），供 CI 卡验收。
pub fn problem_count(r : ReportData, min_han : Int32) -> Int32 {
  r.problems.length() +
  r.dup_reports.length() +
  r.near_dup_reports.length() +
  r.banned_hits.length() +
  short_chapters(r, min_han).length()
}
