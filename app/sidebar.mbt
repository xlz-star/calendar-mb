///|
/// 侧栏、年视图和两个表单日期选择器共用此迷你月历。
priv enum MiniMode {
  Sidebar
  Annual
  Field(Int32)
}

///|
fn Calendar::mini_grid(
  self : Calendar,
  u : Ui,
  mode : MiniMode,
  anchor : Int32,
  selected : Int32,
  width : Float,
  rh : Float,
  marks? : Map[Int32, Int32],
) -> Div {
  let t = u.t
  let id = match mode {
    Sidebar => "mini"
    Annual => "year"
    Field(_) => "field"
  }
  let picker = @kit.DatePicker::new(
    id,
    anchor,
    u.cx.listener((a, day, w, c) => {
      match mode {
        Annual => a.show(Day, day)
        Sidebar => a.jump(day)
        Field(i) =>
          if a.draft is Some(d) {
            d.pick(i, date(day).to_string(), w, c)
          }
      }
      c.notify()
    }),
    week_start=self.book.first,
  )
  picker.render(
    width,
    rh,
    selected~,
    today=self.now.day,
    adjacent=!(mode is Annual),
    outline_today=mode is Annual && self.grid_focus.is_focused(u.window),
    window=u.window,
    foreground=t.fg,
    muted=t.muted,
    accent=t.accent,
    hover=t.line,
    weekday=i => @store.weekdays[i][:1].to_owned(),
    decorate=(day, b) => {
      if marks is Some(m) && m.get(day) is Some(bits) {
        let strip = row().absolute().bottom(-1).gap(1)
        for k in 0..<3 {
          if (bits & (1 << k)) != 0 {
            strip.child(mark(k, t.calendars[k].dot, size=3)) |> ignore
          }
        }
        b.child(strip) |> ignore
      }
    },
  )
}

///|
fn Calendar::year_grid(self : Calendar, u : Ui, w : Float, h : Float) -> Div {
  let cols = year_columns(w)
  let pad : Float = if w < 500 { 8 } else { 20 }
  let width = ((w - pad) / f(cols) - pad).max(1)
  let rh = ((h / f(12 / cols) - 48) / 7).floor().clamp(min=20, max=34)
  let year = @civil.shift(@civil.month(self.day), 1 - date(self.day).month())
  let last = year + date(year).days_in_year() - 1
  let stop = if self.grid_focus.is_focused(u.window) {
    self.year_stop
  } else {
    None
  }
  let selected = match stop {
    Some(s) if s.title => @civil.FirstDay - 1
    Some(s) => s.day
    None => self.day
  }
  let marks : Map[Int32, Int32] = Map([])
  for e in self.book.shown(year, last) {
    for d in e.span.start.day.max(year)..<=e.span.last().min(last) {
      marks[d] = marks.get(d).unwrap_or(0) | (1 << e.calendar)
    }
  }
  let grid = div()
    .w(w)
    .h(h)
    .flex_col()
    .overflow_y_scroll(self.year_scroll)
    .border_t(1)
    .border_color(u.t.line)
    .pt(6)
  for j in 0..<(12 / cols) {
    let line = row().flex_none().px(pad).gap(pad).h(rh * 7 + 44)
    for i in 0..<cols {
      let day = @civil.shift(year, j * cols + i)
      let b = u
        .button("month-\{day}", (a, _, _) => a.show(Month, day), tab=false)
        .h(28)
        .px(6)
        .self_center()
        .child(
          label(
            month_name(day),
            14,
            if day == @civil.month(self.now.day) {
              u.t.accent
            } else {
              u.t.fg
            },
            weight=650,
          ),
        )
      if stop is Some(s) && s.title && day == s.day {
        b.bg(u.t.line).border(1).border_color(u.t.accent) |> ignore
      }
      line.child(
        div()
        .flex_none()
        .w(width)
        .flex_col()
        .child(b)
        .child(self.mini_grid(u, Annual, day, selected, width, rh, marks~)),
      )
      |> ignore
    }
    grid.child(line) |> ignore
  }
  grid
}

///|
fn Calendar::mini_panel(self : Calendar, u : Ui, width : Float) -> Div {
  let t = u.t
  let shown = self.mini_picker.unwrap_or(self.mini)
  let year = date(shown).year()
  let title = if self.mini_picker is Some(_) {
    year.to_string()
  } else {
    "\{month_name(shown)} \{year}"
  }
  let panel = div()
    .w(width)
    .flex_none()
    .flex_col()
    .track_focus(self.mini_focus)
    .id("mini-panel")
    .rounded(10)
    .focus(s => s.bg(t.subtle))
  let step = (n : Int32) => {
    u
    .button("mini-step-\{n}", (a, _, _) => {
      if a.mini_picker is Some(day) {
        a.mini_picker = Some(@civil.shift(day, n * 12))
      } else {
        a.mini = @civil.shift(a.mini, n)
      }
    })
    .size(26)
    .rounded(13)
    .child(
      icon(if n < 0 { ChevronLeft } else { ChevronRight }, t.text, size=14),
    )
  }
  let head = row()
    .w_full()
    .h(32)
    .child(step(-1))
    .child(
      u
      .button("mini-title", (a, w, _) => {
        a.mini_picker = if a.mini_picker is None { Some(a.mini) } else { None }
        a.mini_focus.focus(w)
      })
      .flex_1()
      .min_w(0)
      .h(30)
      .gap(3)
      .child(label(title, 13, t.fg, weight=650))
      .child(
        icon(
          if self.mini_picker is None {
            ChevronDown
          } else {
            ChevronUp
          },
          t.muted,
          size=14,
        ),
      ),
    )
  panel.child(head.child(step(1))) |> ignore
  if self.mini_picker is Some(cursor) {
    let year_start = @civil.shift(
      @civil.month(cursor),
      1 - date(cursor).month(),
    )
    for j in 0..<4 {
      let line = row().h(47).gap(4)
      for i in 0..<3 {
        let d = @civil.shift(year_start, j * 3 + i)
        let b = u
          .button(
            "choose-\{d}",
            (a, _, _) => a.jump(@civil.shift(d, 0, wanted=a.wanted), keep=true),
            tab=false,
          )
          .flex_1()
          .h(36)
          .text_size(12)
        if d == @civil.month(cursor) {
          b.bg(t.accent).text_color(white) |> ignore
        }
        line.child(b.child(month_name(d, short=true))) |> ignore
      }
      panel.child(line) |> ignore
    }
  } else {
    let active = if self.mini_focus.is_focus_visible(u.window) {
      self.mini
    } else {
      self.day
    }
    panel.child(self.mini_grid(u, Sidebar, shown, active, width, 27)) |> ignore
  }
  panel
}

///|
fn Calendar::next_banner(self : Calendar, u : Ui, e : Event) -> Div {
  let stamp = e.span.start
  let diff = stamp.minute - self.now.minute
  let rel = if stamp.day > self.now.day + 1 {
    compact_date(stamp.day)
  } else if stamp.day > self.now.day {
    "Tomorrow"
  } else if diff == 0 {
    "Now"
  } else if diff < 60 {
    "In \{diff} min"
  } else {
    "In \{diff/60} h"
  }
  let bg = @scene.linear_gradient(
    120,
    @scene.linear_color_stop(rgb(0x161b2bU), 0),
    @scene.linear_color_stop(rgb(0x303955U), 1),
  )
  u
  .button("upcoming", (a, w, c) => a.open(e, false, w, c))
  .w_full()
  .h(130)
  .flex_col()
  .items_start()
  .justify_center()
  .gap(5)
  .px(14)
  .rounded(12)
  .bg(bg)
  .hover(s => s.bg(rgb(0x29334fU)))
  .child(
    row()
    .gap(6)
    .child(mark(e.calendar, u.t.calendars[e.calendar].dot))
    .child(label("NEXT UP", 11, rgb(0xb3c2f0U), weight=600).letter_spacing(1)),
  )
  .child(label(e.title, 18, white, weight=650).w_full())
  .child(label("\{rel} · \{self.clock(stamp.minute)}", 12, rgb(0xc4cdeaU)))
  .child(
    row()
    .h(28)
    .px(10)
    .gap(8)
    .rounded(14)
    .bg(rgb(0x141929U))
    .child(label("Open event", 12, white, weight=550))
    .child(icon(ChevronRight, white, size=14)),
  )
}

///|
fn Calendar::sidebar(self : Calendar, u : Ui, w : Float, h : Float) -> Div {
  let t = u.t
  let panel = div().w(w).h(h).rounded(14).bg(t.card).flex_col().p(14).gap(12)
  let brand = row()
    .h(36)
    .flex_none()
    .gap(9)
    .child(
      center()
      .size(24)
      .rounded(7)
      .bg(t.fg)
      .child(
        label(date(self.now.day).day().to_string(), 12, t.card, weight=700),
      ),
    )
    .child(label("Calendar", 16, t.fg, weight=700).flex_1())
    .child(
      u
      .button("add", (a, w, c) => a.new_event(a.at(a.day), w, c))
      .size(36)
      .rounded(18)
      .bg(t.fg)
      .hover(s => s.bg(t.text))
      .child(icon(Plus, t.card, size=18)),
    )
  let content = div()
    .w_full()
    .flex_1()
    .min_h(0)
    .overflow_y_scroll(self.side_scroll)
    .flex_col()
    .gap(12)
  if self.book.next_up(self.now) is Some(e) {
    content.child(self.next_banner(u, e)) |> ignore
  }
  let list = div()
    .flex_none()
    .flex_col()
    .child(
      label("CALENDARS", 10, t.muted, weight=650)
      .letter_spacing(1.1)
      .pl(6)
      .mb(6),
    )
  for i, name in @store.names {
    let on = self.book.visible[i]
    let ink = t.calendars[i]
    let check = center().size(16).rounded(5).border(1.5).border_color(ink.dot)
    if on {
      check.bg(ink.dot).child(icon(Check, white, size=12)) |> ignore
    }
    list.child(
      u
      .button("visible-\{i}", (a, _, _) => {
        a.book.visible[i] = !a.book.visible[i]
        a.cursor = None
        if a.book.visible[i] && a.notice.has_prefix("Turn on") {
          a.notice = ""
        }
        a.save()
      })
      .h(36)
      .w_full()
      .px(7)
      .gap(10)
      .child(check)
      .child(mark(i, ink.dot))
      .child(
        label(name, 13, if on { t.fg } else { t.muted }, weight=500).flex_1(),
      ),
    )
    |> ignore
  }
  let account = u
    .button("appearance", (a, _, _) => {
      a.settings = !a.settings
      a.mini_picker = None
      a.drawer = false
    })
    .h(42)
    .border_t(1)
    .border_color(t.line)
    .w_full()
    .px(6)
    .gap(9)
    .child(
      center()
      .size(28)
      .rounded(14)
      .bg(
        @scene.linear_gradient(
          130,
          @scene.linear_color_stop(rgb(0xa78bfaU), 0),
          @scene.linear_color_stop(rgb(0x60a5faU), 1),
        ),
      )
      .child(icon(Settings, white)),
    )
    .child(label("Appearance", 13, t.text, weight=550).flex_1())
    .child(icon(ChevronRight, t.muted, size=14))
  content.child(list).child(div().flex_1()).child(self.mini_panel(u, w - 28))
  |> ignore
  panel.child(brand).child(content).child(account)
}
