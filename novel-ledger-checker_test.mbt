///|
test "count_han" {
  assert_eq(@novel-ledger-checker.count_han("第1章《开始》abc"), 4)
}

///|
test "parse_cn_number" {
  assert_eq(@novel-ledger-checker.parse_cn_number("一百二十三"), 123)
  assert_eq(@novel-ledger-checker.parse_cn_number("十"), 10)
  assert_eq(@novel-ledger-checker.parse_cn_number("九十九"), 99)
}

///|
test "parse_heading" {
  match @novel-ledger-checker.parse_heading("第12章《封账房》") {
    Some((no, title)) => {
      assert_eq(no, 12)
      assert_eq(title, "封账房")
    }
    None => assert_true(false)
  }
  match @novel-ledger-checker.parse_heading("第十二章 公议台的茶") {
    Some((no, title)) => {
      assert_eq(no, 12)
      assert_eq(title, "公议台的茶")
    }
    None => assert_true(false)
  }
  assert_true(@novel-ledger-checker.parse_heading("普通正文一行") is None)
}

///|
test "extract_money" {
  let got = @novel-ledger-checker.extract_money(
    "他欠三十两，又还了10元和一百块，两个人没说话。",
  )
  assert_eq(got.length(), 3)
  assert_eq(got[0], "三十两")
  assert_eq(got[1], "10元")
  assert_eq(got[2], "一百块")
}

///|
test "analyze_report" {
  let text = "第1章《甲》\n他欠了十两银子，嘴角勾起。\n这是一段足够长的重复文字用来测试检测。\n\n第3章《甲》\n这是一段足够长的重复文字用来测试检测。\n"
  let report = @novel-ledger-checker.analyze(
    text,
    @novel-ledger-checker.default_banned(),
  )
  assert_true(report.contains("缺章：第2章"))
  assert_true(report.contains("标题重名"))
  assert_true(report.contains("出现2次"))
  assert_true(report.contains("嘴角勾起"))
  assert_true(report.contains("十两：1次"))
}

///|
test "money_reconcile" {
  let ok = @novel-ledger-checker.money_reconcile(
    "他欠三十两。\n后来还了十两，余下二十两。\n",
  )
  assert_true(ok.contains("欠30 还10 余20"))
  assert_true(ok.contains("勾稽一致"))
  let bad = @novel-ledger-checker.money_reconcile(
    "他欠三十两，还了十两，余下五两。\n",
  )
  assert_true(bad.contains("不一致"))
  let (v, u) = @novel-ledger-checker.parse_money_value("一百块")
  assert_eq(v, 100)
  assert_eq(u, "块")
}

///|
test "character_stats" {
  let text = "第1章《甲》\n沈独进门，沈独坐下，阿满倒茶。\n第2章《乙》\n阿满出门。\n"
  let out = @novel-ledger-checker.character_stats(text, [
    "沈独", "阿满", "顾铁衣",
  ])
  assert_true(out.contains("沈独：共2次"))
  assert_true(out.contains("第1章(2)"))
  assert_true(out.contains("阿满：共2次"))
  assert_true(out.contains("顾铁衣：未出场"))
}

///|
test "analyze_md" {
  let text = "第1章《甲》\n他欠了十两银子。\n第3章《乙》\n正文。\n"
  let md = @novel-ledger-checker.analyze_md(
    text,
    @novel-ledger-checker.default_banned(),
  )
  assert_true(md.contains("# 小说账本机检报告"))
  assert_true(md.contains("| 第1章 | 《甲》 |"))
  assert_true(md.contains("- 缺章：第2章"))
  assert_true(md.contains("| 十两 | 1 |"))
}

///|
test "analyze_json" {
  let text = "第1章《甲\"乙》\n他欠了十两银子。\n"
  let out = @novel-ledger-checker.analyze_json(
    text,
    @novel-ledger-checker.default_banned(),
  )
  assert_true(out.contains("\"total_han\""))
  assert_true(out.contains("甲\\\"乙"))
  assert_true(out.contains("{\"amount\": \"十两\", \"count\": 1}"))
  assert_eq(@novel-ledger-checker.json_escape("a\\b"), "a\\\\b")
}

///|
test "short_chapters_min" {
  let text = "第1章《甲》\n短。\n第2章《乙》\n这是一章比较长的正文内容用来超过下限测试。\n"
  let out = @novel-ledger-checker.analyze_with(
    text,
    @novel-ledger-checker.default_banned(),
    10,
  )
  assert_true(out.contains("第1章《甲》汉字1，低于下限10，差9"))
  assert_true(!out.contains("第2章《乙》汉字"))
  assert_eq(@novel-ledger-checker.parse_nonneg_int("8000"), 8000)
  assert_eq(@novel-ledger-checker.parse_nonneg_int("8k"), -1)
  assert_eq(@novel-ledger-checker.parse_nonneg_int(""), -1)
}

///|
test "parse_banned_list" {
  let got = @novel-ledger-checker.parse_banned_list(
    "# 编辑部词表\n嘴角勾起\n\n  眼中闪过  \n嘴角勾起\n# 注释\n心中一震\n",
  )
  assert_eq(got.length(), 3)
  assert_eq(got[0], "嘴角勾起")
  assert_eq(got[1], "眼中闪过")
  let merged = @novel-ledger-checker.merge_banned(["甲", "乙"], ["乙", "丙"])
  assert_eq(merged.length(), 3)
  assert_eq(merged[2], "丙")
}

///|
test "usage_and_version" {
  assert_true(@novel-ledger-checker.VERSION.contains("."))
  let u = @novel-ledger-checker.usage_text()
  assert_true(u.contains("--banned-file"))
  assert_true(u.contains("--min"))
  assert_true(u.contains("近似重复"))
  assert_true(u.contains(@novel-ledger-checker.VERSION))
}

///|
test "boundary_empty_and_no_chapters" {
  let empty = @novel-ledger-checker.analyze(
    "",
    @novel-ledger-checker.default_banned(),
  )
  assert_true(empty.contains("章节数 0"))
  assert_true(empty.contains("无重复段落"))
  assert_true(empty.contains("无近似重复段落"))
  let plain = @novel-ledger-checker.analyze(
    "只有正文，没有章号。\n第二行也是正文。\n",
    @novel-ledger-checker.default_banned(),
  )
  assert_true(plain.contains("章节数 0"))
  assert_true(plain.contains("章号连续"))
}

///|
test "boundary_cn_heading_and_numbers" {
  match
    @novel-ledger-checker.parse_heading("第一百二十三章《大结局》") {
    Some((no, title)) => {
      assert_eq(no, 123)
      assert_eq(title, "大结局")
    }
    None => assert_true(false)
  }
  assert_eq(@novel-ledger-checker.parse_cn_number("一万"), 10000)
  assert_eq(@novel-ledger-checker.parse_cn_number("两百"), 200)
  assert_eq(@novel-ledger-checker.parse_cn_number("abc"), -1)
  assert_true(@novel-ledger-checker.parse_heading("第章《无号》") is None)
  assert_true(@novel-ledger-checker.parse_heading("第0章《零》") is None)
}

///|
test "boundary_money" {
  // 「两」作量词不算金额；中文大额可解析
  let got = @novel-ledger-checker.extract_money(
    "两个人抬着两百两银子进门。",
  )
  assert_eq(got.length(), 1)
  assert_eq(got[0], "两百两")
  let (v, u) = @novel-ledger-checker.parse_money_value("一万贯")
  assert_eq(v, 10000)
  assert_eq(u, "贯")
  let none_ctx = @novel-ledger-checker.money_reconcile(
    "桌上放着十两银子。\n",
  )
  assert_true(none_ctx.contains("未识别到"))
}

///|
test "boundary_short_dup_ignored" {
  // 汉字不足10的重复短句不报重复段落，避免误报对话口头禅
  let out = @novel-ledger-checker.analyze(
    "第1章《甲》\n他说好。\n他说好。\n",
    @novel-ledger-checker.default_banned(),
  )
  assert_true(out.contains("无重复段落"))
}

///|
test "para_similarity_percent" {
  let a = "沈独把账本压在桌上，抬头看着门外站着的人，慢慢说道规矩立在这里，谁来都一样。"
  // 完全相同为 100；改四个字的复制仍在阈值 80 以上
  assert_eq(@novel-ledger-checker.para_similarity_percent(a, a), 100)
  let b = "沈独把契纸压在桌上，抬头看着门外站着的人，缓缓说道规矩立在这里，谁来都一样。"
  assert_true(@novel-ledger-checker.para_similarity_percent(a, b) >= 80)
  // 无关段落远低于阈值
  let c = "阿满去厨房烧水，锅里的米粥咕嘟作响，窗外雪落满了院子里的青石板路。"
  assert_true(@novel-ledger-checker.para_similarity_percent(a, c) < 80)
  // 空串与单字不崩溃
  assert_eq(@novel-ledger-checker.para_similarity_percent("", "甲"), 0)
}

///|
test "near_dup_detection" {
  // 改字复制：完全相同检测抓不到，近似重复应报出并带相似度
  let text = "第1章《甲》\n沈独把账本压在桌上，抬头看着门外站着的人，慢慢说道规矩立在这里，谁来都一样。\n第2章《乙》\n沈独把契纸压在桌上，抬头看着门外站着的人，缓缓说道规矩立在这里，谁来都一样。\n"
  let out = @novel-ledger-checker.analyze(
    text,
    @novel-ledger-checker.default_banned(),
  )
  assert_true(out.contains("无重复段落"))
  assert_true(out.contains("近似重复段落"))
  assert_true(out.contains("相似度"))
  // 三格式口径一致：MD 有小节，JSON 有字段
  let md = @novel-ledger-checker.analyze_md(
    text,
    @novel-ledger-checker.default_banned(),
  )
  assert_true(md.contains("## 近似重复段落"))
  assert_true(md.contains("相似度"))
  let json = @novel-ledger-checker.analyze_json(
    text,
    @novel-ledger-checker.default_banned(),
  )
  assert_true(json.contains("\"near_dup_reports\""))
  assert_true(json.contains("相似度"))
  // 近似重复计入问题总数（退出码据此为 1）
  let r = @novel-ledger-checker.collect(
    text,
    @novel-ledger-checker.default_banned(),
  )
  assert_eq(r.near_dup_reports.length(), 1)
  assert_eq(@novel-ledger-checker.problem_count(r, 0), 1)
}

///|
test "near_dup_short_and_unrelated_ignored" {
  // 汉字不足 20 的相似短句不报，避免误报对话口头禅
  let short = @novel-ledger-checker.analyze(
    "第1章《甲》\n他把门推开走了进去。\n他把门推开走了出来。\n",
    @novel-ledger-checker.default_banned(),
  )
  assert_true(short.contains("无近似重复段落"))
  // 足够长但内容无关的段落不报
  let unrelated = @novel-ledger-checker.analyze(
    "第1章《甲》\n沈独把账本压在桌上，抬头看着门外站着的人，慢慢说道规矩立在这里，谁来都一样。\n阿满去厨房烧水，锅里的米粥咕嘟作响，窗外雪落满了院子里的青石板路。\n",
    @novel-ledger-checker.default_banned(),
  )
  assert_true(unrelated.contains("无近似重复段落"))
}

///|
test "problem_count" {
  let dirty = @novel-ledger-checker.collect(
    "第1章《甲》\n嘴角勾起。\n第3章《乙》\n正文。\n",
    @novel-ledger-checker.default_banned(),
  )
  // 缺章1 + 禁词1 = 2
  assert_eq(@novel-ledger-checker.problem_count(dirty, 0), 2)
  let clean = @novel-ledger-checker.collect(
    "第1章《甲》\n他推门进来，把账本放在桌上。\n",
    @novel-ledger-checker.default_banned(),
  )
  assert_eq(@novel-ledger-checker.problem_count(clean, 0), 0)
  assert_true(@novel-ledger-checker.problem_count(clean, 8000) > 0)
}
