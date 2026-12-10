# funnel 的 test case ( @makechart/viewer 的 mctest )
mk = (names, values) ->
  raw: names.map (n, i) -> {stage: n, users: values[i]}
  binding: {name: {key: \stage}, value: {key: \users}}
shop = mk ["Visit", "Add to cart", "Checkout", "Payment", "Repeat purchase"], [12400 4830 2150 1640 520]
hire = mk <[投遞 履歷篩選 面試 發出錄取 到職]>, [860 312 96 24 18]
# 順序亂掉的資料: 給 sort 用
mess = mk <[C A D B]>, [300 1000 80 640]
# 兩個管道, 各一個漏斗
channels = do ->
  raw = []
  [[\Ads, [120000 3600 540 90]], [\Organic, [80000 2400 720 150]]].map ([c, vs]) ->
    vs.map (v, i) -> raw.push {channel: c, stage: <[Impression Click Sign-up Paid]>[i], count: v}
  {raw, binding: {name: {key: \stage}, value: {key: \count}, category: {key: \channel}}}
# 帶單位, 而且同一階段有好幾列 ( 要加總 )
dup = do ->
  r = mctest.random 7
  raw = []
  <[Lead Qualified Proposal Won]>.map (n, i) ->
    for j from 0 til 3 => raw.push {stage: n, amount: Math.round(1000 / (i + 1) * (0.5 + r!))}
  {raw, binding: {name: {key: \stage}, value: {key: \amount, unit: ' USD'}}}

click = (sel, opt = {}) -> (c, ctx) ->
  n = ctx.root.querySelectorAll(sel)[opt.idx or 0]
  n.dispatchEvent new MouseEvent(\click, {bubbles: true, shift-key: !!opt.shift})
name-filter-is = (exp) -> (c) ->
  v = ((c.binding.name or {}).filter or {}).value
  if JSON.stringify(v) != JSON.stringify(exp) => throw new Error("name filter: #{JSON.stringify v}, 應為 #{JSON.stringify exp}")

mctest.suite do
  size: [480, 360]
  data:
    shop: shop, hire: hire, mess: mess, channels: channels, dup: dup
    empty: {raw: [], binding: {name: {key: \stage}, value: {key: \users}}}
    noname: {raw: [{v: 50}, {v: 30}, {v: 10}], binding: {value: {key: \v}}}
    # 第一段是 0: 百分比與轉換率不能除以 0
    zero: mk <[A B C]>, [0 40 10]
  cases:
    * name: "default", data: \shop
    * name: "zh", data: \hire
    * name: "dup-unit", data: \dup
    * name: "sort-none", data: \mess
    * name: "sort-desc", data: \mess, config: {sort: \desc}
    * name: "height-value", data: \shop, config: {shape: {height: \value}}
    * name: "bar", data: \shop, config: {shape: {style: \bar, gap: 12}}
    * name: "bar-round", data: \shop, config: {shape: {style: \bar, round: 40, gap: 6}}
    * name: "neck-0", data: \hire, config: {shape: {neck: 0}}
    * name: "color-stage", data: \shop, config: {color: {mode: \stage}}
    * name: "color-stroke", data: \shop, config: {color: {stroke: \#fff, strokeWidth: 2}}
    * name: "palette", data: \shop, config: {palette: {colors: <[#c0392b #333333]>}}
    * name: "label-side", data: \shop, config: {label: {position: \side}}
    * name: "label-split", data: \shop, config: {label: {position: \split}}
    * name: "label-off", data: \shop, config: {label: {show: false}, color: {mode: \stage}}
    * name: "label-value-only", data: \shop, config: {label: {name: false, percent: false}}
    * name: "label-color", data: \shop, config: {label: {color: \#000000}}
    * name: "conv-off", data: \shop, config: {conversion: {show: false}}
    * name: "conv-first", data: \shop, config: {conversion: {base: \first, format: \.1%}}
    * name: "horizontal", data: \shop, config: {orientation: \horizontal}
    * name: "horizontal-split", data: \hire, config: {orientation: \horizontal, label: {position: \split}}
    * name: "horizontal-bar-side", data: \shop, config: {orientation: \horizontal, shape: {style: \bar, gap: 8}, label: {position: \side}}
    * name: "channels", data: \channels
    * name: "channels-series", data: \channels, config: {color: {mode: \series}}
    * name: "channels-horizontal", data: \channels, config: {orientation: \horizontal}
    * name: "update", data: \shop, steps: (c) -> d = hire; c.set-raw d.raw, d.binding
    * name: "click", data: \shop
      steps:
        * click 'path.data', idx: 2
        * name-filter-is <[Checkout]>
    * name: "click-shift", data: \shop
      steps:
        * click 'path.data', idx: 1
        * click 'path.data', idx: 3, shift: true
        * name-filter-is ["Add to cart", "Payment"]
    * name: "click-twice", data: \shop
      steps:
        * click 'path.data', idx: 1
        * click 'path.data', idx: 1
        * name-filter-is undefined
    * name: "hover-tip", data: \shop
      steps: (c, ctx) ->
        n = ctx.root.querySelectorAll('path.data')[2]
        n.dispatchEvent new MouseEvent(\mousemove, {bubbles: true, clientX: 10, clientY: 10})
        txt = c.tip.tip.textContent
        if !/Checkout/.test(txt) or !/2\.15k/.test(txt) => throw new Error("tip: #txt")
    * name: "empty", data: \empty
    * name: "no-name", data: \noname
    * name: "zero-first", data: \zero
    * name: "interactions", data: \shop
      steps: (c) ->
        i = c.interactions!
        if JSON.stringify(i) != JSON.stringify({click: <[name]>}) => throw new Error("interactions: #{JSON.stringify i}")

# 小尺寸
mctest.suite do
  size: [300, 220]
  data: {shop, channels}
  cases:
    * name: "small", data: \shop
    * name: "small-split", data: \shop, config: {label: {position: \split}}
    * name: "small-channels", data: \channels

# 範例 ( mod.sample ) 三組都畫得出來
mctest.suite do
  size: [480, 360]
  data: {shop}
  cases: [[0 \en] [1 \zh-TW] [2 \en] [2 \zh-TW]].map ([i, lng]) ->
    name: "sample-#i-#lng", data: \shop
    steps: (c) -> s = c.mod.sample {idx: i, lng}; c.set-raw s.raw, s.binding

# 樣式預設集 ( mod.styles ): 直接拿 mod 裡的 config 套, 跟網站一樣只合併部分設定
style = (id) -> (c) ->
  c.config c.mod.styles.find(-> it.id == id).config
  c.resize!
  c.render!
# 流動粒子的位置是時鐘的函式, 每次跑都不一樣: 比對時拿掉位置、顏色與透明度, 只比個數與大小
flow-norm = [[/(<circle class="flow-dot") cx="[^"]*" cy="[^"]*" fill="[^"]*" opacity="[^"]*"/g, '$1']]

mctest.suite do
  size: [480, 360]
  data: {shop}
  normalize: flow-norm
  cases: <[default classic bars rounded horizontal flow minimal]>.map (id) ->
    name: "style-#id", data: \shop, steps: [style(id)]

dot-xy = (ctx) -> Array.from(ctx.root.querySelectorAll '.flow-dot').map (n) -> "#{n.getAttribute \cx},#{n.getAttribute \cy}"
mctest.suite do
  size: [480, 360]
  data: {shop, channels}
  normalize: flow-norm
  cases:
    * name: "flow", data: \shop, config: {flow: {show: true}}
    * name: "flow-horizontal", data: \shop, config: {orientation: \horizontal, flow: {show: true}}
    * name: "flow-bar", data: \shop, config: {shape: {style: \bar, gap: 12}, flow: {show: true, density: 20, size: 3}}
    # 兩組: 小的那組粒子少
    * name: "flow-channels", data: \channels, config: {flow: {show: true}}
    # 時鐘往前走, 粒子要跟著動
    * name: "flow-move", data: \shop, config: {flow: {show: true}}
      steps: (c, ctx) ->
        a = dot-xy ctx
        c.anim.step 400
        b = dot-xy ctx
        if !a.length => throw new Error("沒有粒子")
        if a.join(' ') == b.join(' ') => throw new Error("step 之後粒子沒有動")
    # 走到最後一段的粒子比例要貼近 最後一段 / 第一段 ( 520 / 12400 ), 其餘依序在各段流失
    * name: "flow-ratio", data: \shop, config: {flow: {show: true, density: 200}}
      steps: (c) ->
        fl = c._flow.out.flows.0
        N = fl.dots.length
        kept = fl.dots.filter(-> !(it.drop?)).length
        exp = Math.round(N * 520 / 12400)
        if Math.abs(kept - exp) > 1 => throw new Error("走到底的粒子 #kept / #N, 應約為 #exp")
        # 在第一段流失的 ( drop 最小的那群 ) 約為 1 - 4830 / 12400
        d0 = Math.min.apply Math, fl.dots.filter(-> it.drop?).map(-> it.drop)
        lost = fl.dots.filter(-> it.drop == d0).length
        exp = Math.round(N * (1 - 4830 / 12400))
        if Math.abs(lost - exp) > 1 => throw new Error("第一段流失 #lost / #N, 應約為 #exp")
    * name: "flow-off", data: \shop, config: {flow: {show: true}}
      steps: (c, ctx) ->
        c.config {flow: {show: false}}
        c.resize!
        c.render!
        if ctx.root.querySelectorAll('.flow-dot').length => throw new Error("關掉之後粒子還在")
