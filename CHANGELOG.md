# Change Logs

## v0.0.2

 - stages enter one after another, each growing down from its top edge, like pouring into the funnel
 - `flow`: an optional animation of particles pouring through the funnel. At each stage a share of them drops out to the side,
   so what drops out matches the conversion rate. Options: `show` ( off by default ), `density`, `speed`, `size`, `color`.
   Driven by the chart's animation clock, so pause, speed and frame-by-frame recording apply; still under reduced motion
 - new style `flow` ( 流動 )


## v0.0.1

 - init release: a funnel chart, one stage per row, narrowing from the first stage to the last
   - dimensions: `name` ( stage ), `value`, and an optional `category` that draws one funnel per group side by side
   - `shape.style`: `funnel` ( joined trapezoids ) or `bar` ( centered bars, with optional connector shading )
   - `shape.height`: equal heights, or heights by value ( short stages keep room for two lines of text )
   - `shape.neck`, `shape.gap`, `shape.round`, `shape.connector`
   - `orientation`: `vertical` ( top to bottom ) or `horizontal` ( left to right )
   - `sort`: keep the data order, or largest first
   - `color.mode`: `gradient` ( first palette color fading stage by stage ), `stage` ( a palette color per stage ) or `series` ( a color per group )
   - labels with stage name, value and share of the first stage, placed `inside` ( moved outside when they don't fit ), at the `side`, or `split` ( names on one side, values on the other )
   - conversion rate between stages ( against the previous or the first stage ), e.g. `↓ 42%`
   - small shares get more digits automatically while the percent formats are left at their defaults ( 0.45% instead of 0% )
   - tooltip with the shares of the first and previous stages; legend when the color mode needs one
   - clicking a stage filters `name` ( shift-click adds or removes ), declared in `interactions`
 - add `samples` / `sample({lng, idx})`: e-commerce conversion, hiring pipeline, and a marketing funnel by channel ( en / zh-TW )
 - add `styles`: `default`, `classic`, `bars`, `rounded`, `horizontal`, `minimal`
 - add test cases, including one `style-*` case per style
