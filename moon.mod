// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
//
// To add a dependency, run this command in your terminal:
//   moon add moonbitlang/x
//
// Or manually declare it in `import`, for example:
// import {
//   "moonbitlang/x@0.4.6",
// }

name = "username/novel-ledger-checker"

version = "0.3.0"

readme = "README.md"

repository = "https://github.com/yhccasu-maker/novel-ledger-checker"

license = "MIT"

keywords = [ "novel", "text", "checker", "cli" ]

preferred_target = "native"

description = "中文长篇小说账本与文本机检工具：逐章字数、章号连续性、重复与近似重复段落、禁词扫描、金额核对与自动对账"

import {
  "moonbitlang/x@0.5.10",
}
