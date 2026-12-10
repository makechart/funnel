# @makechart/funnel

Funnel chart for makechart: shows how many items are left at each stage of a process, such as visits to purchases, or applicants to hires.


## Dimensions

 - `name` ( NCO ): the stage. Stages keep the data order unless `sort` is `desc`; rows with the same stage are summed.
 - `value` ( R ): the count at that stage. The unit of the binding is appended to the values.
 - `category` ( C, optional ): draws one funnel per group, side by side ( stacked when horizontal ), on the same scale.


## Config

 - `orientation`: `vertical` or `horizontal`.
 - `sort`: `none` ( data order ) or `desc`.
 - `shape`: `style` ( `funnel` / `bar` ), `height` ( `equal` / `value` ), `neck`, `gap`, `round`, `connector`.
 - `color`: `mode` ( `gradient` / `stage` / `series` ), `fade`, `stroke`, `strokeWidth`.
 - `label`: `show`, `position` ( `inside` / `side` / `split` ), `name`, `value`, `percent`, `format`, `percentFormat`, `color`, `font`.
 - `conversion`: `show`, `base` ( `previous` / `first` ), `format`, `color`, `font`.
 - `panel`: `title`, `gap`, `font` ( used when `category` is bound ).
 - `flow`: `show`, `density`, `speed`, `size`, `color`. Particles pour through the funnel and drop out at each stage by the conversion rate. They follow the chart's animation clock ( pause, speed, frame-by-frame recording ) and stay still when the system asks for reduced motion.
 - plus the shared `tip`, `legend`, palette, font and background options.


## Styles

`default`, `classic`, `bars`, `rounded`, `horizontal`, `flow`, `minimal`. Each style only lists what differs from the defaults.


## Development

    npm install
    npm run build
    npx mctest


## License

MIT
