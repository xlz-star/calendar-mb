///|
fn inset(width : Float) -> Float {
  if width < 600 {
    4
  } else {
    12
  }
}

///|
fn main_width(width : Float) -> Float {
  (width - inset(width) * 2 - (if width >= 1000 { 248 } else { 0 })).max(1)
}

///|
fn year_columns(width : Float) -> Int32 {
  if width >= 860 {
    4
  } else if width >= 650 {
    3
  } else if width >= 360 {
    2
  } else {
    1
  }
}

///|
fn Calendar::header(
  self : Calendar,
  u : Ui,
  w : Float,
  h : Float,
  side : Bool,
) -> Div {
  let t = u.t
  let narrow = h > 70
  let body = div()
    .w(w)
    .h(h)
    .flex_col()
    .justify_center()
    .gap(4)
    .px(if narrow { 8 } else { 16 })
  let line = row().h(42).gap(if narrow { 4 } else { 8 })
  if !side {
    line.child(
      u
      .button("show-side", (a, _, _) => a.drawer = true)
      .size(30)
      .child(icon(PanelLeft, t.text)),
    )
    |> ignore
  }
  let size : Float = if w < 440 { 15 } else if w < 800 { 19 } else { 24 }
  let date_title = row().min_w(0).overflow_hidden().gap(6).flex_1()
  let mut year = date(self.day).year().to_string()
  if self.view != Year {
    let short = w < 520 || (!narrow && w < 840)
    let title = match self.view {
      Day =>
        "\{@store.weekdays[@civil.weekday(self.day)]} \{date(self.day).day()} \{month_name(self.day,short=true)}"
      Week => {
        let first = @civil.week(self.day, self.book.first)
        let start = first.max(@civil.FirstDay)
        let end = (first + 6).min(@civil.LastDay)
        if date(start).year() != date(end).year() && w >= 520 {
          year = "\{date(start).year()} – \{date(end).year()}"
        }
        if date(start).month() != date(end).month() && w >= 520 {
          "\{month_name(start,short=true)} – \{month_name(end,short=true)}"
        } else {
          month_name(self.day, short~)
        }
      }
      _ => month_name(self.day, short~)
    }
    date_title.child(label(title, size, t.fg, weight=700)) |> ignore
  }
  if w >= 345 || self.view == Year {
    date_title.child(
      label(
        year,
        size,
        if self.view == Year {
          t.fg
        } else {
          t.muted
        },
        weight=550,
      ),
    )
    |> ignore
  }
  line.child(date_title) |> ignore
  let tabs = row().bg(t.field).rounded(24).shadow_sm().p(3).gap(2)
  for i, view in [Day, Week, Month, Year] {
    let title = ["Day", "Week", "Month", "Year"][i]
    let b = u.choice("view-\{title}", title, self.view == view, (a, win, _) => {
      a.show(view, a.day)
      a.root_focus.focus(win)
    })
    if narrow {
      b.flex_1() |> ignore
    } else {
      b.px(if w > 860 { 16 } else { 11 }) |> ignore
    }
    tabs.child(b) |> ignore
  }
  if !narrow {
    line.child(tabs) |> ignore
  }
  let nav = row().gap(if narrow { 3 } else { 8 }).justify_end()
  if !narrow {
    nav.flex_1() |> ignore
  }
  let sz : Float = if narrow { 30 } else { 38 }
  for i in [-1, 0, 1] {
    let b = u
      .button("nav-\{i}", (a, win, _) => {
        if i == 0 {
          a.jump(a.now.day)
        } else {
          a.step(i)
        }
        a.root_focus.focus(win)
      })
      .rounded(22)
      .bg(t.page)
      .h(sz)
    if i == 0 {
      b
      .px(if narrow { 8 } else { 16 })
      .child(label("Today", 12, t.fg, weight=550))
      |> ignore
    } else {
      b.w(sz).child(icon(if i < 0 { ChevronLeft } else { ChevronRight }, t.fg))
      |> ignore
    }
    nav.child(b) |> ignore
  }
  if !side {
    nav.child(
      u
      .button("quick-add", (a, win, c) => a.new_event(a.at(a.day), win, c))
      .size(sz)
      .rounded(20)
      .bg(t.page)
      .child(icon(Plus, t.fg)),
    )
    |> ignore
  }
  body.child(line.child(nav)) |> ignore
  if narrow {
    body.child(tabs.w_full()) |> ignore
  }
  body
}

///|
fn Calendar::list(self : Calendar, u : Ui, day : Int32, width : Float) -> Div {
  let t = u.t
  let b = div().flex_col().w(width).gap(6)
  b.child(
    row()
    .gap(6)
    .child(
      label("\{compact_date(day)}, \{date(day).year()}", 16, t.fg, weight=650).flex_1(),
    )
    .child(
      u
      .button("agenda-day", (a, _, _) => a.show(Day, day))
      .px(10)
      .h(32)
      .child(label("Open day", 12, t.text)),
    )
    .child(
      u
      .button("agenda-close", (a, w, c) => a.dismiss(w, c))
      .size(30)
      .child(icon(X, t.muted)),
    ),
  )
  |> ignore
  for e in self.book.shown(day, day) {
    let text = self.segment_label(e.span, day)
    let ink = t.calendars[e.calendar]
    b.child(
      u
      .button("row-\{e.id}", (a, w, c) => a.open(e, false, w, c))
      .bg(ink.fill)
      .h(54)
      .w_full()
      .px(10)
      .gap(10)
      .child(mark(e.calendar, ink.dot))
      .child(
        div()
        .flex_1()
        .min_w(0)
        .flex_col()
        .child(label(e.title, 14, ink.label, weight=600))
        .child(label(text, 11, ink.label)),
      ),
    )
    |> ignore
  }
  b
}

///|
fn Calendar::overlay(
  self : Calendar,
  u : Ui,
  width : Float,
  height : Float,
) -> Div {
  let max_w = (width - 16).clamp(min=1, max=394)
  let max_h = (height - 16).clamp(min=1, max=540)
  let inner = (max_w - 32).max(1)
  let (content, scroll, point) = match self.draft {
    Some(d) => (self.editor(u, d, inner), d.scroll, d.center)
    None => {
      let (day, at) = self.agenda.unwrap()
      (self.list(u, day, inner), self.list_scroll, Some(at))
    }
  }
  let left = match point {
    Some(p) if p.x + max_w + 18 < width => p.x + 10
    Some(p) if p.x - max_w > 18 => p.x - max_w - 10
    _ => (width - max_w) / 2
  }
  let top = match point {
    Some(p) => (p.y - 84).clamp(min=8, max=(height - max_h - 8).max(8))
    None => (height - max_h) / 2
  }
  let card = div()
    .absolute()
    .left(left)
    .top(top)
    .w(max_w)
    .max_h(max_h)
    .p(16)
    .rounded(16)
    .bg(u.t.card)
    .shadow_lg()
    .flex_col()
    .overflow_y_scroll(scroll)
    .occlude()
    .focus_trap(u.window.use_focus_handle("modal"))
    .child(content.flex_none())
  let mask = rect(0, 0, width, height)
    .bg(rgba(0x00000025U))
    .occlude()
    .on_mouse_down(
      Left,
      u.cx.listener((a, _, w, c) => {
        a.dismiss(w, c)
        c.notify()
      }),
    )
  mask.child(card.on_mouse_down(Left, (_, w, _) => w.stop_propagation()))
}

///|
impl @ui.Render for Calendar with fn render(self, window, cx) {
  for field in self.retired {
    cx.app().release(field)
  }
  self.retired.clear()
  let (width, height) = window.viewport_size()
  let t = theme(self.book.appearance, window)
  let u : Ui = { cx, window, t, }
  let margin = inset(width)
  let side = width >= 1000
  let w = main_width(width)
  let x = width - margin - w
  let y = margin + (if self.notice == "" { 0 } else { 44 })
  let h = (height - y - margin).max(1)
  let head : Float = if w < 740 { 94 } else { 64 }
  let root = div()
    .size_full()
    .overflow_hidden()
    .bg(t.page)
    .text_color(t.fg)
    .text_size(13)
    .track_focus(self.root_focus)
    .key_context("Calendar")
    .on_key_down(
      cx.listener((a, e, win, c) => {
        a.key(e, win, c)
        c.notify()
      }),
    )
    .capture_action(
      @ui.input_escape,
      cx.handler((a, win, c) => {
        a.escape(win, c)
        win.stop_propagation()
        c.notify()
      }),
    )
    .on_mouse_move(cx.listener((a, e, _, c) => a.follow(e.position, c)))
    .on_mouse_up(
      Left,
      cx.listener((a, e, win, c) => a.release(e.position, win, c)),
    )
  if window.focused_id() is None {
    self.root_focus.focus(window)
  }
  if side {
    root.child(self.sidebar(u, 236, h).absolute().left(margin).top(y)) |> ignore
  }
  let main = rect(x, y, w, h).rounded(14).overflow_hidden().bg(t.card)
  self.grid = None
  if self.settings {
    main.child(self.appearance(u, w, h)) |> ignore
  } else {
    let bh = (h - head).max(1)
    let content = match self.view {
      Month => self.month_grid(u, x, y + head, w, bh)
      Week | Day => self.time_grid(u, x, y + head, w, bh)
      Year => self.year_grid(u, w, bh)
    }
    content
    .absolute()
    .left(0)
    .top(head)
    .track_focus(self.grid_focus)
    .on_mouse_down(Left, cx.listener((a, e, w, c) => a.press(e.position, w, c)))
    .on_scroll_wheel(
      cx.listener((a, e, w, c) => {
        if a.scroll_grid(-e.delta_y) {
          a.follow(e.position, c)
          w.stop_propagation()
          c.notify()
        }
      }),
    )
    |> ignore
    main.child(self.header(u, w, head, side)).child(content) |> ignore
  }
  root.child(main) |> ignore
  if self.blocked {
    root.child(rect(0, y, width, h).bg(rgba(0x00000020U)).occlude()) |> ignore
  }
  if self.notice != "" {
    let bar = rect(margin, margin, width - 2 * margin, 38)
      .rounded(8)
      .bg(t.field)
      .flex_row()
      .items_center()
      .px(12)
      .gap(6)
      .child(icon(Info, t.muted))
      .child(label(self.notice, 12, t.text).flex_1())
    bar.child(
      u
      .button("notice", (a, _, _) => {
        if a.blocked {
          a.load()
        } else if a.unsaved {
          a.save()
        } else {
          a.notice = ""
        }
      })
      .h(30)
      .px(10)
      .child(if self.blocked || self.unsaved { "Retry" } else { "Dismiss" }),
    )
    |> ignore
    root.child(bar) |> ignore
  }
  if self.toast is Some(_) {
    root.child(
      row()
      .absolute()
      .bottom(20)
      .left(((width - 216) / 2).max(0))
      .w(216)
      .h(46)
      .rounded(12)
      .shadow_md()
      .bg(t.fg)
      .px(12)
      .occlude()
      .child(label("Event deleted", 13, t.card).flex_1())
      .child(
        u
        .button("undo", (a, _, _) => a.replay(true))
        .h(30)
        .px(10)
        .hover(s => s.bg(t.muted.opacity(0.35)))
        .child(label("Undo", 13, t.card, weight=650)),
      ),
    )
    |> ignore
  }
  if self.drawer && !side {
    root.child(
      rect(0, 0, width, height)
      .bg(rgba(0x00000055U))
      .occlude()
      .on_mouse_down(
        Left,
        cx.listener((a, _, _, c) => {
          a.drawer = false
          c.notify()
        }),
      )
      .child(
        self
        .sidebar(u, (width - 16).clamp(min=1, max=270), height - 16)
        .absolute()
        .top(8)
        .left(8)
        .occlude()
        .focus_trap(window.use_focus_handle("drawer"))
        .on_mouse_down(Left, (_, win, _) => win.stop_propagation()),
      ),
    )
    |> ignore
  }
  if self.draft is Some(_) || self.agenda is Some(_) {
    root.child(self.overlay(u, width, height)) |> ignore
  }
  root.into_any()
}
