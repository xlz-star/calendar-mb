///|
fn setting(
  u : Ui,
  width : Float,
  title : String,
  detail : String,
  control : Div,
) -> Div {
  let narrow = width < 550
  let heading = div()
    .flex_col()
    .gap(3)
    .child(label(title, 14, u.t.fg, weight=600))
    .child(label(detail, 12, u.t.muted))
  let item = div()
    .flex_none()
    .w_full()
    .py(14)
    .border_b(1)
    .border_color(u.t.line)
    .gap(10)
  if narrow {
    item.flex_col() |> ignore
  } else {
    item.flex_row().items_center() |> ignore
    heading.flex_1() |> ignore
  }
  item.child(heading).child(control)
}

///|
fn Calendar::options(
  _self : Calendar,
  u : Ui,
  id : String,
  values : Array[String],
  selected : Int32,
  apply : (Calendar, Int32) -> Unit,
) -> Div {
  let b = row()
    .bg(u.t.field)
    .rounded(20)
    .p(3)
    .border(1)
    .border_color(u.t.line)
    .gap(2)
    .flex_wrap()
  for i, s in values {
    b.child(
      u
      .choice(id + s, s, i == selected, (a, _, _) => {
        apply(a, i)
        a.save()
      })
      .px(if values.length() > 3 { 6 } else { 13 }),
    )
    |> ignore
  }
  b
}

///|
fn Calendar::swatches(
  self : Calendar,
  u : Ui,
  role : Int32,
  width : Float,
) -> Div {
  let a = self.book.appearance
  let size = (width / 8).clamp(min=26, max=36)
  let group = row().flex_wrap()
  for i, c in (if role == 0 { accents } else { dots }) {
    let selected = a.swatches[role] == i
    let blocked = a.conflict(role, i)
    let control = u
      .button("color-\{role}-\{i}", (app, _, _) => {
        if blocked is Some(name) {
          app.notice = "That color is too close to \{name}. Choose a different shade."
        } else {
          app.book.appearance.swatches[role] = i
          if app.notice.has_prefix("That color") {
            app.notice = ""
          }
          app.save()
        }
      })
      .size(size)
      .rounded(size / 2)
    let ring = center().size(size - 2).rounded(size)
    let dot = center().size(size - 10).bg(rgb(c)).rounded(size)
    if selected {
      ring.border(2).border_color(u.t.fg) |> ignore
      dot.child(icon(Check, white, size=14)) |> ignore
    }
    if blocked is Some(_) {
      dot.opacity(0.35) |> ignore
    }
    group.child(control.child(ring.child(dot))) |> ignore
  }
  group
}

///|
fn Calendar::appearance(self : Calendar, u : Ui, w : Float, h : Float) -> Div {
  let t = u.t
  let a = self.book.appearance
  let pad : Float = if w < 520 { 14 } else { 28 }
  let width = (w - pad * 2).min(740).max(1)
  let head = row()
    .flex_none()
    .w_full()
    .h(60)
    .px(pad)
    .gap(12)
    .border_b(1)
    .border_color(t.line)
    .child(
      u
      .button("back", (s, _, _) => s.settings = false)
      .size(34)
      .child(icon(ChevronLeft, t.fg)),
    )
    .child(label("Appearance", 20, t.fg, weight=700))
  let body = div()
    .flex_col()
    .flex_none()
    .w(width)
    .pb(24)
    .pt(16)
    .child(
      div()
      .text_size(13)
      .text_color(t.muted)
      .child(
        "Changes are saved on this computer. Each calendar uses a distinct color.",
      ),
    )
  body.child(
    setting(
      u,
      width,
      "Mode",
      "Light, dark or system",
      self.options(u, "mode", ["Light", "Dark", "System"], a.mode, (s, i) => {
        s.book.appearance.mode = i
      }),
    ),
  )
  |> ignore
  body.child(
    setting(
      u,
      width,
      "Accent",
      "Today and selections",
      self.swatches(u, 0, width),
    ),
  )
  |> ignore
  body.child(
    setting(
      u,
      width,
      "Neutral",
      "Page and background",
      self.options(u, "neutral", @store.neutrals, a.neutral, (s, i) => {
        s.book.appearance.neutral = i
      }),
    ),
  )
  |> ignore
  for i, name in @store.names {
    body.child(
      setting(u, width, name, "Calendar color", self.swatches(u, i + 1, width)),
    )
    |> ignore
  }
  body.child(
    setting(
      u,
      width,
      "Week starts on",
      "All calendar grids",
      self.options(u, "start", @store.weekdays, self.book.first, (s, i) => {
        s.book.first = i
        s.week_top = @civil.week(@civil.month(s.day), i)
        s.offset = 0
      }),
    ),
  )
  |> ignore
  body.child(
    setting(
      u,
      width,
      "Time format",
      "Events and time labels",
      self.options(
        u,
        "format",
        ["24-hour", "12-hour"],
        if self.book.twelve {
          1
        } else {
          0
        },
        (s, i) => s.book.twelve = i == 1,
      ),
    ),
  )
  |> ignore
  body.child(
    row()
    .gap(8)
    .mt(18)
    .flex_wrap()
    .child(
      u
      .button("reset-appearance", (s, _, _) => {
        s.book.appearance = @store.Appearance::default()
        if s.notice.has_prefix("That color") {
          s.notice = ""
        }
        s.save()
      })
      .h(38)
      .px(12)
      .bg(t.page)
      .child(label("Reset appearance", 13, t.text)),
    )
    .child(
      u
      .button("done", (s, _, _) => s.settings = false)
      .h(38)
      .px(12)
      .bg(t.accent)
      .hover(z => z.bg(t.accent.opacity(0.85)))
      .child(label("Back to calendar", 13, white, weight=600)),
    ),
  )
  |> ignore
  div()
  .w(w)
  .h(h)
  .flex_col()
  .child(head)
  .child(
    div()
    .flex_1()
    .min_h(0)
    .overflow_y_scroll(self.settings_scroll)
    .flex_col()
    .items_center()
    .child(body),
  )
}
