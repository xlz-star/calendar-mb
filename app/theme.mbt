///|
/// 颜色及其用途改编自 Ray Tien 的 gpui-calendar b2d70f2d（MIT）。
using @scene {rgb, rgba}

///|
type Color = @scene.Rgba

///|
using @ui {type Div, type Window, type Point, div}

///|
using @store {type Book, type Event}

///|
using @civil {type Span, type Stamp, type Slot, date}

///|
type Cx = @ui.Context[Calendar]

///|
pub let background : Color = rgb(0xf4f5f9U)

///|
let white : Color = rgb(0xffffffU)

///|
let accents : Array[UInt32] = [
  0xd92d20U, 0xbf5400U, 0x03853cU, 0x01817cU, 0x116fe8U, 0x6262eaU, 0x9252daU, 0xcc378cU,
]

///|
let dots : Array[UInt32] = [
  0xe15b4dU, 0xd16c00U, 0xb07c00U, 0x1f9d55U, 0x029697U, 0x3b6cf6U, 0x9d6fe3U, 0xd65b9cU,
]

///|
let fills : Array[Array[UInt32]] = [
  [
    0xffebe8U, 0xffece0U, 0xfdf2d0U, 0xe4f5eaU, 0xdaf7f6U, 0xe8efffU, 0xf2edfeU,
    0xffe9f3U,
  ],
  [
    0x3b2228U, 0x3c2923U, 0x383125U, 0x18352fU, 0x133137U, 0x213052U, 0x322941U,
    0x362639U,
  ],
]

///|
let labels : Array[Array[UInt32]] = [
  [
    0x6a2d25U, 0x663305U, 0x713f12U, 0x14532dU, 0x024d4dU, 0x1e3a8aU, 0x4a366bU,
    0x642c49U,
  ],
  [
    0xfec4bbU, 0xfec7a2U, 0xf5dc86U, 0x9be8b9U, 0x93e5e4U, 0xb4ccffU, 0xdbcafeU,
    0xfebfdcU,
  ],
]

///|
let surfaces : Array[Array[UInt32]] = [
  [
    0xf4f5f9U, 0xffffffU, 0xf8f9fcU, 0xffffffU, 0xeceef4U, 0x161b2bU, 0x3f485cU,
    0x636d83U,
  ],
  [
    0x0b0d14U, 0x131724U, 0x161a28U, 0x1c2132U, 0x262d40U, 0xeef0f8U, 0xbcc3d6U,
    0x8a93adU,
  ],
  [
    0xf5f5f5U, 0xffffffU, 0xf9f9f9U, 0xffffffU, 0xeeeeeeU, 0x1c1c1cU, 0x484848U,
    0x6d6d6dU,
  ],
  [
    0x0d0d0dU, 0x181818U, 0x1b1b1bU, 0x222222U, 0x292929U, 0xf0f0f0U, 0xc3c3c3U,
    0x949494U,
  ],
  [
    0xf6f5f3U, 0xffffffU, 0xfaf9f8U, 0xffffffU, 0xf0eeebU, 0x211b14U, 0x4f473eU,
    0x746b62U,
  ],
  [
    0x100d0aU, 0x1c1711U, 0x1f1a14U, 0x272119U, 0x30291fU, 0xf3f0edU, 0xc9c2baU,
    0x9c9287U,
  ],
]

///|
priv struct Ink {
  dot : Color
  fill : Color
  label : Color
}

///|
priv struct Theme {
  page : Color
  card : Color
  subtle : Color
  field : Color
  line : Color
  fg : Color
  text : Color
  muted : Color
  accent : Color
  calendars : Array[Ink]
}

///|
fn theme(a : @store.Appearance, window : Window) -> Theme {
  let dark = if a.mode == 1 || (a.mode == 2 && window.appearance() is Dark) {
    1
  } else {
    0
  }
  let c = surfaces[a.neutral * 2 + dark]
  {
    page: rgb(c[0]),
    card: rgb(c[1]),
    subtle: rgb(c[2]),
    field: rgb(c[3]),
    line: rgb(c[4]),
    fg: rgb(c[5]),
    text: rgb(c[6]),
    muted: rgb(c[7]),
    accent: rgb(accents[a.swatches[0]]),
    calendars: Array::makei(3, i => {
      let j = a.swatches[i + 1]
      Ink::{
        dot: rgb(dots[j]),
        fill: rgb(fills[dark][j]),
        label: rgb(labels[dark][j]),
      }
    }),
  }
}

///|
priv struct Ui {
  cx : Cx
  window : Window
  t : Theme
}

///|
fn rect(x : Float, y : Float, w : Float, h : Float) -> Div {
  div().absolute().left(x).top(y).w(w).h(h)
}

///|
fn row() -> Div {
  div().flex_row().items_center()
}

///|
fn center() -> Div {
  row().justify_center()
}

///|
fn label(s : String, size : Float, color : Color, weight~ : Int32 = 400) -> Div {
  div()
  .min_w(0)
  .text_size(size)
  .font_weight(weight)
  .text_color(color)
  .truncate()
  .child(s)
}

///|
fn icon(name : @icons.IconName, color : Color, size~ : Float = 16) -> @ui.Svg {
  @icons.icon(name).size(size).text_color(color).flex_none()
}

///|
fn Ui::button(
  self : Ui,
  id : String,
  action : (Calendar, Window, Cx) -> Unit,
  tab~ : Bool = true,
) -> Div {
  let t = self.t
  let b = center()
    .id(id)
    .flex_none()
    .cursor_pointer()
    .rounded(8)
    .hover(s => s.bg(t.line))
    .active(s => s.bg(t.muted.opacity(0.25)))
    .on_click(
      self.cx.listener((a, _, w, c) => {
        action(a, w, c)
        c.notify()
      }),
    )
  if tab {
    b
    .track_focus(self.window.use_focus_handle(id).tab_stop(true))
    .focus(s => s.bg(t.accent.opacity(0.16)))
    .on_key_down(
      self.cx.listener((a, e, w, c) => {
        if e.keystroke.key == "enter" || e.keystroke.key == "space" {
          w.stop_propagation()
          if !e.is_held {
            action(a, w, c)
            c.notify()
          }
        }
      }),
    )
    |> ignore
  }
  b
}

///|
fn Ui::choice(
  self : Ui,
  id : String,
  title : String,
  on : Bool,
  action : (Calendar, Window, Cx) -> Unit,
) -> Div {
  let b = self
    .button(id, action)
    .rounded(18)
    .h(32)
    .text_size(12)
    .font_weight(if on { 600 } else { 400 })
    .text_color(if on { self.t.fg } else { self.t.text })
  if on {
    b.bg(self.t.page) |> ignore
  }
  b.child(title)
}

///|
let months : Array[String] = [
  "January", "February", "March", "April", "May", "June", "July", "August", "September",
  "October", "November", "December",
]

///|
fn month_name(day : Int32, short~ : Bool = false) -> String {
  let name = months[date(day).month() - 1]
  if short {
    name[:3].to_owned()
  } else {
    name
  }
}

///|
fn compact_date(day : Int32) -> String {
  "\{month_name(day,short=true)} \{date(day).day()}"
}

///|
fn f(n : Int32) -> Float {
  Float::from_int(n)
}
