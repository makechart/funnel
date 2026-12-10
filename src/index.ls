module.exports =
  pkg:
    name: 'funnel', version: '0.0.2'
    # lite: 不帶 d3 的 base. 補間走 chart.anim, 可以逐格錄影 ( 見 @plotdb/chart utils/anim )
    extend: {name: "@makechart/base", version: "^0.2.2", path: "lite/index.html"}
    dependencies: []
    i18n:
      "zh-TW":
        # dimension
        "name": "階段"
        "value": "數值"
        "category": "分組"
        # tooltip
        "of first": "佔第一階段"
        "of previous": "佔上一階段"
        # config: 區塊
        "orientation": "方向"
        "sort": "排序"
        "shape": "形狀"
        "color": "顏色"
        "label": "標籤"
        "conversion": "轉換率"
        "panel": "分組"
        "flow": "流動"
        # config: 項目
        "style": "樣式"
        "height": "每段高度"
        "neck": "最小寬度"
        "gap": "間距"
        "round": "圓角"
        "connector": "連接陰影"
        "mode": "顏色模式"
        "fade": "漸淡程度"
        "stroke": "描邊顏色"
        "strokeWidth": "描邊粗細"
        "show": "顯示"
        "position": "位置"
        "percent": "百分比"
        "format": "格式"
        "percentFormat": "百分比格式"
        "base": "比較基準"
        "title": "標題"
        "font": "字型"
        "density": "粒子數量"
        "speed": "流過時間"
        "size": "粒子大小"
        # config: 選項
        "vertical": "垂直"
        "horizontal": "水平"
        "none": "原順序"
        "desc": "數值遞減"
        "funnel": "漏斗"
        "bar": "長條"
        "equal": "等高"
        "stage": "每段一色"
        "gradient": "單色漸層"
        "series": "每組一色"
        "inside": "段內"
        "side": "側邊"
        "split": "兩側"
        "previous": "上一階段"
        "first": "第一階段"
  init: ({root, context, t, pubsub}) ->
    pubsub.fire \init, mod: mod {context, t}

svgns = "http://www.w3.org/2000/svg"
# 沒指定 palette 時的配色: 藍色開頭. 預設的 palette 是紅色開頭, 單色漸層的漏斗看起來像警示
default-palette = name: \funnel, colors: <[#2f6fde #f2994a #27ae8f #9b6cd1 #e5534b #56b4e9 #c7a03b]>
# 標籤與圖形之間的距離 ( px )
GAP = 6

num = (v) -> if v? and v != '' and isFinite(+v) => +v else null
# konfig 把 false / 0 的預設值丟掉 ( 見 @plotdb/chart 的 default-config ), 沒設定時要自己補
on-off = (v, def) -> if v? => !!v else def
# konfig 的 color widget 會用 ldcolor.web 轉預設值, `auto` 會變成 `transparent`, 兩者都算自動
is-auto = (c) -> !c or c in <[auto transparent]>
clamp = (v, a, b) -> if v < a => a else if v > b => b else v

# 依語言取字串, 比對順序同 @plotdb/chart: 完整碼 -> `-` 前段 -> zh* 對 zh-TW / zh-CN -> en
i18n = (t, lng) ->
  if typeof(t) != \object => return t
  l = "#{lng or ''}"
  for k in [l, l.split('-').0, (if /^zh/i.test(l) => (if /cn|sg|hans/i.test(l) => \zh-CN else \zh-TW) else '')]
    if k and t[k]? => return t[k]
  t.en

# 字太長就從尾巴截掉, 補上刪節號. 以字元 ( 不是 UTF-16 code unit ) 為單位才不會切壞 emoji
ellipsis = (text, max, width) ->
  if width(text) <= max => return text
  cs = Array.from text
  [lo, hi] = [0, cs.length]
  while lo < hi
    m = Math.ceil((lo + hi) / 2)
    if width(cs.slice(0, m).join('').trimEnd! + '…') <= max => lo = m else hi = m - 1
  if lo == 0 => '' else cs.slice(0, lo).join('').trimEnd! + '…'

# 百分比格式. 使用者沒改預設 ( .0% ) 時, 很小的比例多給位數, 不然 0.45% 會變成 0%
smart-pct = (format, fmt) ->
  if fmt and fmt != \.0% => return format.from fmt
  [f0, f1, f2] = <[.0% .1~% .2~%]>.map -> format.from it
  (v) -> if v == 0 or Math.abs(v) >= 0.0995 => f0(v) else if Math.abs(v) >= 0.00995 => f1(v) else f2(v)

# 多邊形加圓角. 每個角都輸出同一組指令 ( L + Q ), 半徑是 0 也一樣:
# 指令結構固定, 補間才能逐個數字內插 ( 進場時從寬度 0 長出來也靠這個 )
round-poly = (pts, r) ->
  n = pts.length
  d = ''
  for i from 0 til n
    [p0, p1, p2] = [pts[(i + n - 1) % n], pts[i], pts[(i + 1) % n]]
    l1 = Math.hypot(p1.0 - p0.0, p1.1 - p0.1) or 1
    l2 = Math.hypot(p2.0 - p1.0, p2.1 - p1.1) or 1
    k = r <? (l1 / 2) <? (l2 / 2)
    a = [p1.0 + (p0.0 - p1.0) * k / l1, p1.1 + (p0.1 - p1.1) * k / l1]
    b = [p1.0 + (p2.0 - p1.0) * k / l2, p1.1 + (p2.1 - p1.1) * k / l2]
    d += "#{if i == 0 => \M else \L}#{a.0} #{a.1}Q#{p1.0} #{p1.1} #{b.0} #{b.1}"
  d + \Z

# 0 到 1 的偽亂數, 同樣的輸入永遠一樣 ( 流動粒子的位置與順序 ). 不用 Math.random, 重畫才不會跳
hash = (i, salt) -> x = Math.sin(i * 12.9898 + salt * 78.233) * 43758.5453; x - Math.floor(x)

# 混向白色: 單色漸層用. 用 rgb 線性混合, 色相不會跑掉
mix-white = (ldcolor, c, t) ->
  {r, g, b} = ldcolor.rgb c
  f = (v) -> Math.round(v + (255 - v) * t)
  "rgb(#{f r},#{f g},#{f b})"

# 混向黑色: 淺色底上的粒子用
mix-dark = (ldcolor, c, t) ->
  {r, g, b} = ldcolor.rgb c
  f = (v) -> Math.round(v * (1 - t))
  "rgb(#{f r},#{f g},#{f b})"

# 底色上要用深字還是白字 ( 相對亮度, 同 WCAG )
contrast-text = (ldcolor, c) ->
  {r, g, b} = ldcolor.rgb c
  lin = (v) -> v = v / 255; if v <= 0.03928 => v / 12.92 else Math.pow((v + 0.055) / 1.055, 2.4)
  L = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
  # 白字對比 ( 1.05 / (L + .05) ) 與深字對比 ( (L + .05) / .05 ) 取大的那個; 交界大約在 L = .18
  if L > 0.2 => \#1d2125 else \#ffffff

# 範例: 電商轉換 / 招募流程 / 兩個管道的行銷漏斗 ( 有分組 )
sample-list =
  * name: \ecommerce, label: {en: "E-commerce conversion", "zh-TW": "電商轉換"}
    raw: (lng) ->
      names = i18n {
        en: ["Visit", "Add to cart", "Checkout", "Payment", "Repeat purchase"]
        "zh-TW": <[瀏覽 加入購物車 結帳 付款 回購]>
      }, lng
      [12400 4830 2150 1640 520].map (v, i) -> {stage: names[i], users: v}
    binding: {name: {key: \stage}, value: {key: \users}}
  * name: \recruiting, label: {en: "Hiring pipeline", "zh-TW": "招募流程"}
    raw: (lng) ->
      names = i18n {
        en: ["Applied", "Screened", "Interviewed", "Offered", "Hired"]
        "zh-TW": <[投遞 履歷篩選 面試 發出錄取 到職]>
      }, lng
      [860 312 96 24 18].map (v, i) -> {stage: names[i], people: v}
    binding: {name: {key: \stage}, value: {key: \people}}
  * name: \channels, label: {en: "Marketing funnel by channel", "zh-TW": "各管道行銷漏斗"}
    raw: (lng) ->
      names = i18n {
        en: ["Impression", "Click", "Sign-up", "Paid"]
        "zh-TW": <[曝光 點擊 註冊 付費]>
      }, lng
      ch = i18n {en: ["Ads", "Organic"], "zh-TW": <[廣告 自然流量]>}, lng
      ret = []
      [[120000 3600 540 90], [80000 2400 720 150]].map (vs, j) ->
        vs.map (v, i) -> ret.push {channel: ch[j], stage: names[i], count: v}
      ret
    binding: {name: {key: \stage}, value: {key: \count}, category: {key: \channel}}

mod = ({context, t}) ->
  {chart, ldcolor} = context
  {format, anim: {join}} = chart.utils

  # 範例清單 ( 順序即 sample 的 idx ). 第 0 組不帶 cfg: 舊的 host 只會拿第 0 組且忽略 cfg
  samples: (o = {}) -> sample-list.map -> {name: it.name, label: i18n(it.label, o.lng)}
  # 範例資料 ( 說明卡與樣式縮圖用第 0 組 ). o 可能沒傳 ( 舊 host ); 不可用 this ( 呼叫時可能是 mod 或 chart )
  sample: (o = {}) ->
    s = sample-list[o.idx] or sample-list.0
    ret = {raw: s.raw(o.lng), binding: s.binding}
    if s.cfg => ret.cfg = s.cfg(o.lng)
    ret
  # 樣式預設集: 網站先把設定重設成預設值, 再深度合併 config. 所以只寫跟預設不同的部分
  styles:
    * id: \default, name: {en: "Default", "zh-TW": "預設"}, config: {}
    # 每段一色的梯形, 不畫轉換率, 標籤都在段內
    * id: \classic, name: {en: "Classic", "zh-TW": "經典多色"}
      config:
        color: {mode: \stage}
        shape: {gap: 3}
        conversion: {show: false}
        label: {percent: false}
    # 置中的長條, 段與段之間用淡淡的梯形連起來; 名稱在左、數值在右
    * id: \bars, name: {en: "Bars with connectors", "zh-TW": "長條與連接陰影"}
      config:
        shape: {style: \bar, gap: 14, round: 2, connector: 0.18}
        label: {position: \split}
    # 圓角長條, 每段一樣高, 像一疊藥丸
    * id: \rounded, name: {en: "Rounded steps", "zh-TW": "圓角階梯"}
      config:
        shape: {style: \bar, round: 14, gap: 6, connector: 0, neck: 0.3}
        color: {mode: \stage}
        conversion: {show: false}
    * id: \horizontal, name: {en: "Left to right", "zh-TW": "由左往右"}
      config:
        orientation: \horizontal
        shape: {gap: 4}
    # 小粒子從漏斗口流下來, 每到一段就有一部分從旁邊流失 ( 依轉換率 )
    * id: \flow, name: {en: "Flowing", "zh-TW": "流動"}
      config:
        flow: {show: true}
        shape: {gap: 3}
    # 細長條, 標籤統一排在右側, 沒有轉換率與百分比
    * id: \minimal, name: {en: "Minimal", "zh-TW": "極簡"}
      config:
        shape: {style: \bar, gap: 4, connector: 0}
        color: {fade: 0}
        label: {position: \side, percent: false}
        conversion: {show: false}
  config: do ->
    c = chart.utils.config.from {preset: \default, legend: \legend, tip: \tip}
    auto = (def = \auto) -> {
      type: \color, default: def, presets: <[auto]>
      i18n: {en: {auto: "Auto"}, "zh-TW": {auto: "自動"}}
    }
    font = (size) ->
      ret = JSON.parse(JSON.stringify chart.utils.config.preset.font)
      if size => ret.size.default = size
      ret
    c.palette = {} <<< c.palette <<< default: default-palette
    c.tip.format.default = \.3~s
    # 圖例只說明顏色是哪一段 / 哪一組; 點選隱藏一段會讓後面的轉換率失去意義, 所以不開放
    <[selectable actions crossfilter subset sort]>.map -> delete c.legend[it]
    c.legend.position.default = \bottom
    c <<<
      orientation: type: \choice, values: <[vertical horizontal]>, default: \vertical, desc: {en: "vertical narrows from top to bottom; horizontal narrows from left to right", "zh-TW": "vertical 由上往下收窄；horizontal 由左往右收窄"}
      sort: type: \choice, values: <[none desc]>, default: \none, desc: {en: "order of the stages: none keeps the data order ( stages of a funnel usually have one ), desc puts the largest first", "zh-TW": "階段的順序：none 照資料的順序 ( 漏斗的階段通常本來就有順序 )，desc 由大到小"}
      shape:
        style: type: \choice, values: <[funnel bar]>, default: \funnel, desc: {en: "funnel draws trapezoids that join into one funnel; bar draws a centered bar for each stage", "zh-TW": "funnel 畫成一段段相接的梯形；bar 每個階段畫一條置中的長條"}
        height: type: \choice, values: <[equal value]>, default: \equal, desc: {en: "how tall each stage is: equal gives every stage the same height, value makes it follow the value ( small stages keep a minimum height )", "zh-TW": "每段的高度：equal 每段一樣高，value 依數值大小 ( 太小的階段會保留最小高度 )"}
        neck: type: \number, default: 0.12, min: 0, max: 0.6, step: 0.01, desc: {en: "the narrowest a stage may get, as a share of the full width ( 0 to 0.6 ), so small stages stay visible", "zh-TW": "階段最窄的寬度，佔全寬的比例 ( 0 到 0.6 )，讓很小的階段也看得到"}
        gap: type: \number, default: 2, min: 0, max: 60, step: 1, desc: {en: "space between stages ( px ); widened automatically to fit the conversion rates", "zh-TW": "階段之間的間距 ( px )；顯示轉換率時會自動加大到放得下"}
        round: type: \number, default: 0, min: 0, max: 100, step: 1, desc: {en: "corner radius ( px ), limited to half of the stage height", "zh-TW": "圓角半徑 ( px )，最大到階段高度的一半"}
        connector: type: \number, default: 0.15, min: 0, max: 1, step: 0.01, desc: {en: "opacity of the shading that joins one bar to the next ( bar only ); 0 hides it", "zh-TW": "長條之間連接陰影的不透明度 ( 只有 bar )；0 表示不畫"}
      color:
        mode: type: \choice, values: <[gradient stage series]>, default: \gradient, desc: {en: "gradient fades the first palette color stage by stage, stage gives each stage its own palette color, series gives each group one color", "zh-TW": "gradient 用配色的第一色逐段變淡，stage 每個階段用一個配色，series 每一組用一個顏色"}
        fade: type: \number, default: 0.6, min: 0, max: 1, step: 0.05, desc: {en: "how much lighter the last stage gets in gradient mode ( 0 to 1 )", "zh-TW": "gradient 模式下最後一段變淡的程度 ( 0 到 1 )"}
        stroke: type: \color, default: \#ffffff, desc: {en: "outline color of the stages", "zh-TW": "階段的外框顏色"}
        stroke-width: type: \number, default: 0, min: 0, max: 10, step: 0.5, desc: {en: "outline thickness of the stages ( px )", "zh-TW": "階段的外框粗細 ( px )"}
      label:
        show: type: \boolean, default: true, desc: {en: "write the stage name and value on the chart", "zh-TW": "在圖上寫出階段名稱與數值"}
        position: type: \choice, values: <[inside side split]>, default: \inside, desc: {en: "inside writes the labels in the stages ( moved outside when they don't fit ), side lines them up on one side, split puts names on one side and values on the other", "zh-TW": "inside 寫在階段裡面 ( 放不下時移到外側 )，side 統一排在一側，split 名稱在一側、數值在另一側"}
        name: type: \boolean, default: true, desc: {en: "include the stage name", "zh-TW": "標籤包含階段名稱"}
        value: type: \boolean, default: true, desc: {en: "include the value", "zh-TW": "標籤包含數值"}
        percent: type: \boolean, default: true, desc: {en: "include the share of the first stage", "zh-TW": "標籤包含佔第一階段的百分比"}
        format: type: \format, default: \.3~s, desc: {en: "number format of the values, e.g. .3~s or ,d ( d3-format )", "zh-TW": "數值的格式，例如 .3~s 或 ,d ( d3-format )"}
        percent-format: type: \format, default: \.0%, desc: {en: "format of the share of the first stage, e.g. .1%", "zh-TW": "佔第一階段百分比的格式，例如 .1%"}
        color: (auto!) <<< {desc: {en: "color of the labels; auto picks dark or white text inside the stages for contrast, and the text color outside", "zh-TW": "標籤的顏色；自動時段內依底色選深色或白色，段外用文字顏色"}}
        font: font \0.85em
      conversion:
        show: type: \boolean, default: true, desc: {en: "write the conversion rate between each pair of stages, e.g. ↓ 42%", "zh-TW": "在兩個階段之間寫出轉換率，例如 ↓ 42%"}
        base: type: \choice, values: <[previous first]>, default: \previous, desc: {en: "compare each stage with the previous stage, or with the first stage", "zh-TW": "每個階段跟上一個階段比，或跟第一個階段比"}
        format: type: \format, default: \.0%, desc: {en: "format of the conversion rate, e.g. .1%", "zh-TW": "轉換率的格式，例如 .1%"}
        color: type: \color, default: \currentColor, desc: {en: "color of the conversion rate", "zh-TW": "轉換率的顏色"}
        font: font \0.75em
      flow:
        show: type: \boolean, default: false, desc: {en: "animate small particles pouring through the funnel; at each stage a share of them drops out to the side, following the conversion rate", "zh-TW": "讓小粒子從漏斗口流下來；每到一段，依轉換率有一部分從旁邊流失"}
        density: type: \number, default: 90, min: 4, max: 400, step: 1, desc: {en: "how many particles enter the widest funnel in each round ( most of them drop out along the way ); other groups get fewer by their size", "zh-TW": "每一輪流進最大漏斗的粒子數 ( 大多會在途中流失 )；其他組依大小按比例減少"}
        speed: type: \number, default: 5, min: 0.5, max: 30, step: 0.5, desc: {en: "seconds a particle takes to pass the whole funnel", "zh-TW": "一顆粒子流過整個漏斗要幾秒"}
        size: type: \number, default: 2, min: 0.5, max: 8, step: 0.5, desc: {en: "radius of the particles ( px )", "zh-TW": "粒子的半徑 ( px )"}
        color: (auto!) <<< {desc: {en: "color of the particles; auto uses white or dark inside the stages for contrast, and the stage color once they drop out", "zh-TW": "粒子的顏色；自動時段內依底色用白色或深色，流失後用該段的顏色"}}
      panel:
        title: type: \boolean, default: true, desc: {en: "write the group name above each funnel when a category is bound", "zh-TW": "有綁定分組時，在每個漏斗上方寫出組名"}
        gap: type: \number, default: 24, min: 0, max: 200, step: 1, desc: {en: "space between the funnels of different groups ( px )", "zh-TW": "不同組的漏斗之間的間距 ( px )"}
        font: font \0.9em
    c
  # 段落 ( tab ) 的說明, key 是段落的路徑. preset 的段落由 chart.utils.config.tabinfo 掛上來, 共用的 common 與各處的 font 段落由核心補
  tabinfo: Object.fromEntries(Object.entries(chart.utils.config.tabinfo({legend: \legend, tip: \tip})).filter(([k]) -> !/^legend\/(sort|subset)/.test k)) <<<
    legend: desc: {en: "names of the colors: the stages, or the groups; shown when the color mode needs one", "zh-TW": "顏色代表的名稱：階段或分組；顏色模式需要時才顯示"}
    shape: desc: {en: "the look of the stages: funnel or bars, heights, gaps and corners", "zh-TW": "階段的外形：漏斗或長條、高度、間距與圓角"}
    color: desc: {en: "how the stages are colored", "zh-TW": "階段的配色方式"}
    label: desc: {en: "stage names, values and shares written on the chart", "zh-TW": "寫在圖上的階段名稱、數值與百分比"}
    conversion: desc: {en: "the rate from one stage to the next, written between them", "zh-TW": "寫在兩個階段之間、從一個階段到下一個的轉換率"}
    flow: desc: {en: "an animation of particles pouring through the funnel and dropping out stage by stage", "zh-TW": "粒子流過漏斗、逐段流失的動畫"}
    panel: desc: {en: "one funnel per group when a category is bound: titles and spacing", "zh-TW": "綁定分組時每組各畫一個漏斗：標題與間距"}
  dimension:
    name: {type: \NCO, name: "name", priority: 10}
    value: {type: \R, name: "value", priority: 20}
    # 選填: 每組各畫一個漏斗, 並排比較
    category: {type: \C, name: "category", priority: 30, optional: true}

  init: ->
    self = @
    @tint = new chart.utils.tint!
    @g = view: @layout.get-group \view
    mk = (cls) ~>
      n = document.createElementNS svgns, \g
      n.setAttribute \class, cls
      @g.view.appendChild n
    @g <<<
      panel: mk \panels
      flow: mk \flows
      leader: mk \leaders
      label: mk \labels
      conv: mk \conversions
      title: mk \titles
    @legend = new chart.utils.legend do
      layout: @layout
      name: \legend
      root: @root
      shape: (d) -> @setAttribute \fill, (self.legend-color or {})[d.key] or \#ccc
      cfg: selectable: false
    @g.flow.setAttribute \pointer-events, \none
    # 錄影 ( manual ) 時時鐘只靠 step 前進, 粒子跟著一起走
    @anim.on \step, ~> @local.flow-tick!
    @tip = new chart.utils.tip {
      root: @root
      accessor: ({evt}) ~>
        d = evt.target and evt.target.__data__
        s = d and d.item
        if !(s and s.stage and evt.target.classList.contains(\data)) => return null
        f = format.from(@cfg.tip.format or \.3~s)
        pf = format.from \.1%
        unit = (@binding.value or {}).unit or ''
        alt = [
          (if s.idx > 0 and s.first => "#{pf s.value / s.first} #{t('of first')}" else '')
          (if s.idx > 0 and s.prev => "#{pf s.value / s.prev} #{t('of previous')}" else '')
        ].filter(-> it).join ' / '
        return
          group: if @multi => s.series.name else ''
          name: s.name
          value: "#{f s.value}#unit"
          value-alt: alt
      range: ~> @layout.get-node \view .getBoundingClientRect!
    }

  destroy: ->
    @_flow-stop = true
    if @_flow-raf => cancelAnimationFrame @_flow-raf
    if @tip => @tip.destroy!
    if @legend => @legend.destroy!

  # 點一段就送 filter. chart.filter 會幫我們 parse / bind / resize / render, 這裡不用做事
  filter: ->
  interactions: -> {click: <[name]>}

  parse: ->
    has-name = !!@binding.name
    has-cat = !!@binding.category
    order = []
    stage-of = {}
    series-of = {}
    @series = []
    @data.map (d, i) ~>
      name = if !has-name => "#{i + 1}" else if d.name? => "#{d.name}".trim! else ''
      v = num d.value
      # 試算表尾巴的空白列
      if !name and !(v?) => return
      if !stage-of[name] =>
        stage-of[name] = {name, total: 0, idx: order.length}
        order.push stage-of[name]
      cat = if has-cat => (if d.category? => "#{d.category}".trim! else '') else ''
      if !(s = series-of[cat]) =>
        s = series-of[cat] = {key: cat, name: cat, value: {}}
        @series.push s
      # 同一組同一階段有好幾列時加總 ( 例如原始的逐筆紀錄 )
      v = if v? and v > 0 => v else 0
      s.value[name] = (s.value[name] or 0) + v
      stage-of[name].total += v
    @multi = has-cat and @series.length > 1
    @stages = order

  resize: ->
    cfg = @cfg
    @vertical = cfg.orientation != \horizontal
    @tip.toggle(if cfg.tip.enabled? => cfg.tip.enabled else true)
    stages = @stages.slice!
    if cfg.sort == \desc => stages.sort (a, b) -> (b.total - a.total) or (a.idx - b.idx)

    # 顏色: 先依序取色, 顏色才會照階段 / 組別的順序對到配色
    @tint.set(cfg.palette or default-palette)
    @tint.reset!
    mode = cfg.color.mode or \gradient
    stages.map (s) ~> if mode == \stage => @tint.get s.name
    @series.map (s) ~> s.color = @tint.get(if s.key == '' => \__single else s.key)
    if mode == \stage => stages.map (s) ~> s.color = @tint.get s.name
    fade = clamp(cfg.color.fade ? 0.6, 0, 1)
    n = stages.length
    color-of = (series, stage, i) ~>
      switch mode
      | \stage => stage.color
      | \series => series.color
      | otherwise =>
        base = if @multi => series.color else @series.0.color
        mix-white ldcolor, base, (if n > 1 => fade * i / (n - 1) else 0)

    # 篩選: name 有 filter 時沒選中的階段變淡
    f = ((@binding.name or {}).filter or {}).value
    @items = @series.map (series) ~>
      first = null
      prev = null
      list = stages.map (stage, i) ~>
        v = series.value[stage.name] or 0
        # := 寫回外層的變數; LiveScript 在內層函式用 = 會宣告新的區域變數
        if i == 0 => first := v
        ret = {
          key: "#{series.key}\u0000#{stage.name}", stage, name: stage.name, idx: i, series
          value: v, first, prev, color: color-of(series, stage, i)
          picked: !f or (stage.name in f)
        }
        prev := v
        ret
      {series, list}
    @vmax = Math.max.apply(Math, [1e-9] ++ @items.map((p) -> Math.max.apply(Math, [0] ++ p.list.map (.value))))

    # 圖例: 只在顏色本身需要說明時顯示. 單色漸層不需要; 每段一色時名字已經寫在圖上, 但標籤關掉時就要靠圖例
    @legend-color = {}
    lg = if mode == \series and @multi => @series.map (s) ~> @legend-color[s.key] = s.color; {key: s.key, text: s.name}
    else if mode == \stage and !on-off(cfg.label.show, true) => stages.map (s) ~> @legend-color[s.name] = s.color; {key: s.name, text: s.name}
    else []
    @legend.data lg
    @legend.config({} <<< cfg.legend <<< {selectable: false, actions: false, sort: {mode: \none}})
    @legend.update!
    lc = @root.querySelector('.pdl-layout').classList
    lc.toggle \legend-bottom, (cfg.legend.position == \bottom)
    lc.toggle \no-legend, !@legend.enabled!
    @layout.update false
    @local.layout!

  render: ->
    {cfg, g, geo, vertical: vt} = @
    tween = (n, attrs, opt = {}) ~> @anim.tween n, attrs, opt
    drop = (n) -> tween n, {opacity: 0}, {remove: true}
    dimmed = ((cfg.common or {}).subset or {}).opacity
    dimmed = if dimmed? => dimmed else 0.2
    op = (s) -> if s.picked => 1 else dimmed

    # ---- 每一組一個 g, 裡面是各階段與連接陰影
    pj = join root: g.panel, tag: \g, cls: \panel, data: geo.panels, key: (.key)
    pj.exit.map drop
    pj.nodes.map (pn) ~>
      p = pn.__data__
      # 連接陰影 ( bar ): 上一條的底邊連到下一條的頂邊
      cj = join root: pn, tag: \path, cls: \connector, data: p.connectors, key: (.key)
      cj.exit.map drop
      cj.enter.map (n) ->
        n.setAttribute \d, n.__data__.d0
        n.setAttribute \opacity, 0
        n.setAttribute \pointer-events, \none
      cj.nodes.map (n) ->
        c = n.__data__
        tween n, {d: c.d, fill: c.color, opacity: c.opacity}
      sj = join root: pn, tag: \path, cls: \data, data: p.segs, key: (.key)
      sj.exit.map drop
      sj.enter.map (n) ~>
        n.setAttribute \d, n.__data__.d0
        n.setAttribute \fill, n.__data__.item.color
        n.setAttribute \opacity, 0
        n.addEventListener \click, (e) ~> @local.toggle-select e, n.__data__.item
        # 進場: 一段接一段由頂邊往下長, 像倒進漏斗
        n._enter-delay = n.__data__.item.idx * 90
      sj.nodes.map (n) ->
        s = n.__data__
        delay = n._enter-delay or 0
        n._enter-delay = 0
        tween n, {
          d: s.d, fill: s.item.color, opacity: op(s.item)
          stroke: cfg.color.stroke or \#fff
          "stroke-width": cfg.color.stroke-width or 0
        }, (if delay => {delay, ease: \cubic-out} else {})

    # ---- 標籤引線 ( side / split ): 從圖形邊緣拉到標籤欄
    lj = join root: g.leader, tag: \line, cls: \leader, data: geo.leaders, key: (.key)
    lj.exit.map drop
    lj.enter.map (n) ->
      l = n.__data__
      for k in <[x1 y1 x2 y2]> => n.setAttribute k, l[k]
      n.setAttribute \opacity, 0
      n.setAttribute \stroke, \currentColor
      n.setAttribute \stroke-dasharray, '2 2'
    lj.nodes.map (n) ->
      l = n.__data__
      tween n, {x1: l.x1, y1: l.y1, x2: l.x2, y2: l.y2, opacity: 0.35 * op(l.item)}

    # ---- 文字: 標籤 / 轉換率 / 組名. 一塊字一個 g, 每行一個 text
    text-block = (root, data, cls) ->
      j = join root: root, tag: \g, cls: cls, data: data, key: (.key)
      j.exit.map drop
      j.enter.map (n) ->
        b = n.__data__
        n.setAttribute \transform, "translate(#{b.x},#{b.y})"
        n.setAttribute \opacity, 0
        n.setAttribute \pointer-events, \none
      j.nodes.map (n) ->
        b = n.__data__
        tj = join root: n, tag: \text, data: b.lines.map((t, i) -> {t, i})
        tj.exit.map -> it.remove!
        tj.nodes.map (m) ->
          l = m.__data__
          m.textContent = l.t
          m.setAttribute \text-anchor, b.anchor
          m.setAttribute \dominant-baseline, \central
          m.setAttribute \y, (l.i - (b.lines.length - 1) / 2) * b.lh
          m.setAttribute \font-weight, if l.i == 0 and b.bold => 600 else 400
        n.setAttribute \fill, b.color
        tween n, {transform: "translate(#{b.x},#{b.y})", opacity: b.opacity}
    text-block g.label, geo.labels, \label
    text-block g.conv, geo.convs, \conversion
    text-block g.title, geo.titles, \title

    # ---- 流動粒子: 位置每一格由時鐘算, 這裡只建節點
    dots = geo.flows.reduce(((a, f) -> a ++ f.dots), [])
    fj = join root: g.flow, tag: \circle, cls: \flow-dot, data: dots, key: (.key)
    fj.exit.map -> it.remove!
    fj.nodes.map (n) -> n.__data__._node = n; n.setAttribute \r, n.__data__.r
    @local.flow-tick!
    @local.flow-loop!
    @legend.render!

  # 這張圖自己的工具方法. `local` 是核心保留給圖表的位置, 建構時會綁到實例上, 呼叫端寫 `@local.xxx()`
  local:

    # 量字的探針: 掛在字自己的 group 裡, 字型才會跟實際畫出來的一樣
    metric: (group, font = {}, def) ->
      group.style.fontSize = font.size or def or ''
      group.setAttribute \class, "#{group.getAttribute(\class).split(' ').0} #{(font.family or {}).className or ''}".trim!
      probe = document.createElementNS svgns, \text
      group.appendChild probe
      memo = new Map!
      fs = parseFloat(getComputedStyle(probe).fontSize) or 12
      {
        lh: fs * 1.2
        w: (s) ->
          if !memo.has(s) =>
            probe.textContent = s
            memo.set s, probe.getComputedTextLength!
          memo.get s
        done: -> if probe.parentNode => probe.parentNode.removeChild probe
      }

    # 版面: 先在「流向」座標裡算 ( along 是階段排列的方向, across 是寬度的方向 ), 最後再轉成螢幕座標.
    # 垂直時 along = y、across = x; 水平時反過來. 這樣兩個方向共用同一套計算
    layout: ->
      cfg = @cfg
      vt = @vertical
      box = @layout.get-box \view
      [W, H] = [box.width, box.height]
      ml = @local.metric @g.label, cfg.label.font, \.85em
      mc = @local.metric @g.conv, cfg.conversion.font, \.75em
      mt = @local.metric @g.title, cfg.panel.font, \.9em
      lf = format.from(cfg.label.format or \.3~s)
      pf = smart-pct format, cfg.label.percent-format
      cf = smart-pct format, cfg.conversion.format
      unit = (@binding.value or {}).unit or ''
      show = on-off cfg.label.show, true
      pos = cfg.label.position or \inside
      shape = cfg.shape.style or \funnel
      conv-on = on-off(cfg.conversion.show, true)
      conv-first = cfg.conversion.base == \first
      label-color = cfg.label.color
      n = @stages.length
      np = @items.length
      title-on = @multi and on-off(cfg.panel.title, true)

      # 每一段的文字: name 一行, 數值與百分比一行
      @items.map (p) -> p.list.map (s) ->
        name = if on-off(cfg.label.name, true) => s.name else ''
        val = [
          (if on-off(cfg.label.value, true) => "#{lf s.value}#unit" else '')
          (if on-off(cfg.label.percent, true) and s.first => pf(s.value / s.first) else '')
        ].filter(-> it).join ' · '
        s.text = {name, val}

      # 組與組之間沿著 across 排 ( 垂直時並排, 水平時上下疊 )
      pg = if np > 1 => (cfg.panel.gap ? 24) else 0
      panels = []
      cross = if vt => W else H
      pw = (cross - pg * (np - 1)) / (np or 1)
      th = if title-on => mt.lh + 4 else 0
      conv-txt = (s) ->
        if !conv-on or s.idx == 0 => return ''
        base = if conv-first => s.first else s.prev
        if !base => '' else "#{if vt => '↓' else '→'} #{cf s.value / base}"
      @items.map (p, pi) ->
        # 螢幕座標的組框, 標題固定在上方
        r = if vt => {x: pi * (pw + pg), y: th, w: pw, h: H - th} else {x: 0, y: pi * (pw + pg) + th, w: W, h: pw - th}
        # 流向座標的大小
        [A, C] = if vt => [r.h, r.w] else [r.w, r.h]
        panels.push {p, r, A, C}

      # 轉換率放在兩段之間, 間距至少要放得下它
      convs = @items.map (p) -> p.list.map(conv-txt)
      cw = Math.max.apply(Math, [0] ++ convs.map((l) -> Math.max.apply(Math, [0] ++ l.map((s) -> if s => mc.w(s) else 0))))
      need = if cw > 0 => (if vt => mc.lh + 6 else cw + 10) else 0
      G = Math.max((cfg.shape.gap ? 2), need)

      # 文字的寬高 ( 螢幕方向, 字永遠是橫的 )
      lines-of = (s) ->
        if !show => return []
        if pos == \split => [s.text.name] else [s.text.name, s.text.val].filter(-> it)
      tw = (ls) -> Math.max.apply(Math, [0] ++ ls.map(-> ml.w it))
      bh = (ls) -> ls.length * ml.lh

      # 標籤要佔掉 across 方向多少 [起始側, 結束側]. 垂直時是左右兩欄, 水平時是上下兩列
      reserve = [0, 0]
      all = @items.reduce(((a, p) -> a ++ p.list), [])
      if show and pos == \side =>
        reserve.1 = (if vt => tw(all.reduce(((a, s) -> a ++ lines-of(s)), [])) else Math.max.apply(Math, [0] ++ all.map(-> bh lines-of it))) + GAP * 2
      if show and pos == \split =>
        names = all.map(-> it.text.name).filter(-> it)
        vals = all.map(-> it.text.val).filter(-> it)
        reserve.0 = if !names.length => 0 else if vt => tw(names) + GAP * 2 else ml.lh + GAP * 2
        reserve.1 = if !vals.length => 0 else if vt => tw(vals) + GAP * 2 else ml.lh + GAP * 2
      # 太多會把漏斗擠不見, 最多拿走一半
      cap = (C) -> [reserve.0 <? C * 0.3, reserve.1 <? C * 0.45]

      neck = clamp(cfg.shape.neck ? 0.12, 0, 0.6)
      vmax = @vmax
      eh = cfg.shape.height == \value

      # 段內放不下的標籤 ( inside ) 移到外側, 外側要多少空間要等圖形的大小定了才知道, 所以反覆逼近
      extra = 0
      for iter from 0 til 3
        overflow = 0
        geo = panels.map ({p, r, A, C}) ->
          [r0, r1] = cap(C)
          r1 = r1 >? (extra <? C * 0.45)
          M = (C - r0 - r1) >? 4
          c0 = r0 + M / 2
          L = (A - G * (n - 1)) >? n
          # 每段的長度: 等高, 或依數值 ( 太小的保留一點, 不然名字擠不下 )
          ws = p.list.map -> if eh => (it.value >? vmax * 0.08) else 1
          # 依數值時, 太短的段至少要放得下兩行字; 不夠的從其他段按比例扣
          if eh =>
            mn = (ml.lh * 2 + 6) <? (L / n)
            for k from 0 til 3
              sw = ws.reduce(((a, b) -> a + b), 0) or 1
              ws = ws.map -> (L * it / sw) >? mn
          sw = ws.reduce(((a, b) -> a + b), 0) or 1
          at = 0
          segs = p.list.map (s, i) ->
            len = L * ws[i] / sw
            w = M * ((s.value / vmax) >? neck)
            ret = {item: s, a0: at, a1: at + len, w}
            at += len + G
            ret
          segs.map (sg, i) ->
            nx = segs[i + 1]
            sg.w1 = if shape == \funnel and nx => nx.w else sg.w
          # inside: 放不下就移到結束側 ( 垂直時右邊, 水平時下面 )
          if show and pos == \inside => segs.map (sg) ->
            ls = lines-of sg.item
            [bw, bhh] = [tw(ls), bh(ls)]
            [fa, fc] = if vt => [bhh + 2, bw + 8] else [bw + 8, bhh + 2]
            # 梯形的寬度沿著流向變化, 看字塊兩端中比較窄的那一端
            len = sg.a1 - sg.a0
            k = ((len + fa) / 2 / (len or 1)) <? 1
            room = (sg.w + (sg.w1 - sg.w) * k) <? (sg.w + (sg.w1 - sg.w) * (1 - k))
            sg.inside = fc <= room and fa <= len
            if !sg.inside =>
              # 移出去要的空間: 從漏斗中線算起
              # 水平時一律排在漏斗下方同一列 ( 見下面的轉換 ), 從最寬處算起
              out = (if vt => (sg.w >? sg.w1) / 2 else M / 2) + GAP + (if vt => bw else bhh)
              overflow >?= out - M / 2
          {p, r, A, C, M, c0, segs}
        if overflow <= extra + 0.5 => break
        extra = overflow + 2

      # ---- 轉成螢幕座標
      xy = (r, a, c) -> if vt => [r.x + c, r.y + a] else [r.x + a, r.y + c]
      rad = cfg.shape.round or 0
      # 置中的字不要超出組框 ( 頭尾兩段的字常比段落寬 )
      hclamp = (x, r, w) -> if w >= r.w => r.x + r.w / 2 else clamp(x, r.x + w / 2, r.x + r.w - w / 2)
      out = {panels: [], labels: [], convs: [], titles: [], leaders: [], flows: []}
      @local.flow-geo geo, out, xy
      geo.map ({p, r, A, C, M, c0, segs}, pi) ->
        ps = {key: p.series.key, segs: [], connectors: []}
        out.panels.push ps
        segs.map (sg, i) ->
          s = sg.item
          [a0, a1] = [sg.a0, sg.a1]
          poly = (w0, w1, wa = 1) -> [
            xy(r, a0, c0 - w0 * wa / 2), xy(r, a0, c0 + w0 * wa / 2)
            xy(r, a1, c0 + w1 * wa / 2), xy(r, a1, c0 - w1 * wa / 2)
          ]
          rr = rad <? ((a1 - a0) / 2) <? ((sg.w <? sg.w1) / 2)
          ps.segs.push {
            key: s.key, item: s
            d: round-poly(poly(sg.w, sg.w1), rr)
            # 進場的起點: 壓扁在頂邊 ( 結構跟終點一樣, 才能逐點內插 )
            d0: round-poly([xy(r, a0, c0 - sg.w / 2), xy(r, a0, c0 + sg.w / 2), xy(r, a0, c0 + sg.w / 2), xy(r, a0, c0 - sg.w / 2)], 0)
          }
          nx = segs[i + 1]
          if shape == \bar and nx and (cfg.shape.connector ? 0.15) > 0 =>
            pts = [
              xy(r, a1, c0 - sg.w / 2), xy(r, a1, c0 + sg.w / 2)
              xy(r, nx.a0, c0 + nx.w / 2), xy(r, nx.a0, c0 - nx.w / 2)
            ]
            mid = (a1 + nx.a0) / 2
            ps.connectors.push {
              key: s.key, color: s.color, opacity: cfg.shape.connector ? 0.15
              d: round-poly(pts, 0)
              d0: round-poly([xy(r, mid, c0), xy(r, mid, c0), xy(r, mid, c0), xy(r, mid, c0)], 0)
            }
          # 轉換率: 在這一段與上一段之間
          if i > 0 and (txt = convs[pi][i]) =>
            pv = segs[i - 1]
            [x, y] = xy(r, (pv.a1 + a0) / 2, c0)
            out.convs.push {key: s.key, x, y, lines: [txt], anchor: \middle, lh: mc.lh, color: cfg.conversion.color or \currentColor, opacity: (if s.picked => 1 else 0.4)}

          # 標籤
          if !show => return
          ls = lines-of s
          am = (a0 + a1) / 2
          op = if s.picked => 1 else 0.4
          auto-c = is-auto label-color
          base = {item: s, lh: ml.lh, opacity: op, bold: true}
          if pos == \inside =>
            if sg.inside =>
              [x, y] = xy(r, am, c0)
              out.labels.push {} <<< base <<< {key: s.key, x, y, lines: ls, anchor: \middle, color: (if auto-c => contrast-text(ldcolor, s.color) else label-color)}
            else
              half = (sg.w >? sg.w1) / 2
              col = if auto-c => \currentColor else label-color
              if vt =>
                [x, y] = xy(r, am, c0 + half + GAP)
                # 字太長就截, 不要超出圖外
                mx = (r.x + r.w - x) >? 20
                out.labels.push {} <<< base <<< {key: s.key, x, y, lines: ls.map(-> ellipsis it, mx, ml.w), anchor: \start, color: col}
              else
                # 水平時段落窄, 放不下的標籤高低錯落很亂: 排在漏斗下方對齊的一列, 用引線連回去
                h = bh(ls)
                [x, y] = xy(r, am, c0 + M / 2 + GAP + h / 2)
                lines = ls.map(-> ellipsis it, (a1 - a0) + G - 4, ml.w)
                x = hclamp x, r, tw(lines)
                out.labels.push {} <<< base <<< {key: s.key, x, y, lines, anchor: \middle, color: col}
                [x1, y1] = xy(r, am, c0 + half + 2)
                if y - h / 2 - 2 - y1 > 6 => out.leaders.push {key: "#{s.key}:o", item: s, x1, y1, x2: x1, y2: y - h / 2 - 2}
          else
            col = if auto-c => \currentColor else label-color
            half = (sg.w >? sg.w1) / 2
            # 結束側: 垂直時是右邊一欄 ( 對齊 ), 水平時是下面一列
            side-at = (txts, end) ->
              if !txts.length => return
              if vt =>
                cx = if end => c0 + M / 2 + GAP * 2 else c0 - M / 2 - GAP * 2
                [x, y] = xy(r, am, cx)
                mx = if end => (r.x + r.w - x) >? 20 else (x - r.x) >? 20
                out.labels.push {} <<< base <<< {key: "#{s.key}:#{end}", x, y, lines: txts.map(-> ellipsis it, mx, ml.w), anchor: (if end => \start else \end), color: col, bold: !(pos == \split and end)}
                [x1, y1] = xy(r, am, c0 + (if end => half + 2 else -half - 2))
                out.leaders.push {key: "#{s.key}:#{end}", item: s, x1, y1, x2: x + (if end => -3 else 3), y2: y}
              else
                h = bh(txts)
                cy = if end => c0 + M / 2 + GAP * 2 + h / 2 else c0 - M / 2 - GAP * 2 - h / 2
                [x, y] = xy(r, am, cy)
                lines = txts.map(-> ellipsis it, (a1 - a0) + G - 4, ml.w)
                x = hclamp x, r, tw(lines)
                out.labels.push {} <<< base <<< {key: "#{s.key}:#{end}", x, y, lines, anchor: \middle, color: col, bold: !(pos == \split and end)}
                [x1, y1] = xy(r, am, c0 + (if end => half + 2 else -half - 2))
                # 字被推回框內時引線仍然垂直, 字夠寬, 還是接得到
                out.leaders.push {key: "#{s.key}:#{end}", item: s, x1, y1, x2: x1, y2: y + (if end => -h / 2 - 2 else h / 2 + 2)}
            if pos == \side => side-at ls, true
            else
              side-at (if s.text.name => [s.text.name] else []), false
              side-at (if s.text.val => [s.text.val] else []), true

        if title-on =>
          out.titles.push {key: p.series.key, x: r.x + r.w / 2, y: r.y - th / 2, lines: [ellipsis(p.series.name, r.w, mt.w)], anchor: \middle, lh: mt.lh, color: \currentColor, opacity: 1, bold: true}
      ml.done!
      mc.done!
      mt.done!
      @geo = out

    # ---- 流動粒子
    # 每組一個漏斗, 粒子數依第一段的大小. 每顆粒子事先決定好會流到第幾段才流失:
    # 留到第 i 段的比例 = 第 i 段 / 第一段, 所以看到的流失正好是轉換率. 位置是時間的函式, 由 flow-tick 每格套上
    flow-geo: (geo, out, xy) ->
      cfg = @cfg
      @_flow = null
      if !on-off(cfg.flow.show, false) => return
      v0max = Math.max.apply(Math, [0] ++ geo.map(-> (it.segs.0 or {item: {}}).item.value or 0))
      if !(v0max > 0) => return
      density = clamp(cfg.flow.density ? 90, 1, 400)
      size = clamp(cfg.flow.size ? 2, 0.5, 20)
      ink = cfg.flow.color
      auto-c = is-auto ink
      geo.map ({p, r, c0, segs}, pi) ->
        if !segs.length => return
        v0 = segs.0.item.value
        if !(v0 > 0) => return
        N = Math.max(3, Math.round(density * v0 / v0max))
        last = segs[segs.length - 1]
        G = if segs.1 => segs.1.a0 - segs.0.a1 else 0
        # 沿著流向某一點的寬度: 段內照梯形內插, 段與段之間接起來
        width-at = (a) ->
          if a <= segs.0.a0 => return segs.0.w
          for sg, i in segs
            if a <= sg.a1 => return sg.w + (sg.w1 - sg.w) * (a - sg.a0) / ((sg.a1 - sg.a0) or 1)
            nx = segs[i + 1]
            if nx and a < nx.a0 => return sg.w1 + (nx.w - sg.w1) * (a - sg.a1) / ((nx.a0 - sg.a1) or 1)
          last.w1
        seg-at = (a) ->
          for sg in segs => if a <= sg.a1 + G / 2 => return sg
          last
        # 存活的門檻平均分布再打散, 流失的數量才會貼近轉換率
        ranks = [0 til N].sort (a, b) -> hash(a, pi * 7 + 1) - hash(b, pi * 7 + 1)
        dots = [0 til N].map (j) ->
          u = (ranks[j] + 0.5) / N
          k = 0
          for sg, i in segs => if i > 0 and (sg.item.value / v0) > u => k = i
          # 中間有一段比較大的時候 ( 資料不是遞減 ), 照樣在第一次掉到門檻以下的地方流失
          for sg, i in segs
            if i > 0 and !((sg.item.value / v0) > u) => k = i - 1; break
          t = (hash(j, pi * 7 + 2) - 0.5) * 0.8
          {
            key: "#{p.series.key}\u0000#j", r: size
            t, side: (if t < 0 => -1 else 1)
            phase: (j + hash(j, pi * 7 + 3) * 0.8) / N
            drop: if k < segs.length - 1 => segs[k].a1 + G / 2 else null
            dcolor: segs[k].item.color
          }
        out.flows.push {
          key: p.series.key, r, c0, dots, width-at
          # 自動: 深色段用白點, 淺色段用同色系的深色點 ( 純黑的點像髒污 )
          ink: (a) ->
            if !auto-c => return ink
            c = seg-at(a).item.color
            if contrast-text(ldcolor, c) == \#ffffff => \#ffffff else mix-dark(ldcolor, c, 0.5)
          dink: (d) -> if auto-c => d.dcolor else ink
          start: segs.0.a0, end: last.a1
        }
      @_flow = {out, xy, speed: clamp(cfg.flow.speed ? 5, 0.1, 120)}

    # 依目前的時鐘時間擺粒子. 時鐘是 chart.anim 的: 暫停、變速與錄影都會跟著
    flow-tick: ->
      if !(f = @_flow) => return
      sec = @anim.time! / 1000
      pre = 14
      drift = 30
      ease-out = (q) -> 1 - (1 - q) * (1 - q)
      for fl in f.out.flows
        T = pre + (fl.end - fl.start) + drift
        for d in fl.dots
          if !(n = d._node) => continue
          p = sec / f.speed + d.phase
          p = p - Math.floor(p)
          a = fl.start - pre + p * T
          op = 1
          if a < fl.start => op = (a - fl.start + pre) / pre
          if d.drop? and a > d.drop =>
            # 流失: 往旁邊滑出去並淡掉
            q = (a - d.drop) / drift
            w = fl.width-at d.drop
            c = d.t * w + (d.side * (w / 2 + 22) - d.t * w) * ease-out(q <? 1)
            a = d.drop + (a - d.drop) * 0.45
            op = 1 - q
            col = fl.dink d
          else if a > fl.end =>
            # 走到底: 從漏斗口出去 ( 轉換成功 )
            q = (a - fl.end) / drift
            c = d.t * fl.width-at(fl.end)
            op = 1 - q
            col = fl.ink fl.end
          else
            c = d.t * fl.width-at(a)
            col = fl.ink a
          [x, y] = f.xy fl.r, a, fl.c0 + c
          n.setAttribute \cx, x
          n.setAttribute \cy, y
          n.setAttribute \fill, col
          n.setAttribute \opacity, clamp(op, 0, 1) * 0.9

    # realtime 時自己跑一個 rAF 迴圈. manual ( 錄影 ) 時靠 anim 的 step 事件; 偏好減少動態時不動
    flow-loop: ->
      if @_flow-raf or @_flow-stop or !(requestAnimationFrame?) => return
      if window.matchMedia and window.matchMedia('(prefers-reduced-motion: reduce)').matches => return
      tick = ~>
        @_flow-raf = null
        if @_flow-stop or !@_flow or !@root.isConnected => return
        if !@anim.manual! and !@anim.paused! => @local.flow-tick!
        @_flow-raf = requestAnimationFrame tick
      @_flow-raf = requestAnimationFrame tick

    # 選取: 單擊只選這一段, shift 增刪, 再點一次選到只剩自己的那段就清空.
    # 走 chart.filter 這條既有的路 ( 同 pie ), host 收到的是同一種 filter 事件
    toggle-select: (evt, d) ->
      k = d.name
      vs = (((@binding.name or {}).filter or {}).value or []).slice!
      vs = if evt and evt.shiftKey =>
        if k in vs => vs.filter (-> it != k) else vs ++ [k]
      else if vs.length == 1 and vs.0 == k => []
      else [k]
      @filter {name: (if vs.length => {type: \index, value: vs} else undefined)}, true
