///|
fn mark(calendar : Int32, color : Color, size~ : Float = 7) -> Div {
  let d = div().size(size).flex_none().bg(color)
  match calendar {
    0 => d.rounded(size)
    1 => d.rounded(2)
    _ => d.rounded(1).rotate(0.7854)
  }
}

///|
fn Calendar::number(
  self : Calendar,
  t : Theme,
  day : Int32,
  side : Float,
  wide~ : Bool = false,
) -> Div {
  let current = day == self.now.day
  let selected = day == self.day
  let out = date(day).month() != date(self.day).month()
  let txt = if wide { compact_date(day) } else { date(day).day().to_string() }
  let b = center()
    .h(side)
    .min_w(side)
    .rounded(side)
    .text_size(if side < 20 { 10 } else { 12 })
    .text_color(if current { white } else if out { t.muted } else { t.fg })
    .font_weight(if current || selected { 650 } else { 500 })
  if current {
    b.bg(t.accent) |> ignore
  }
  if selected && !current {
    b.border(1.5).border_color(t.accent) |> ignore
  }
  if wide {
    b.px(5) |> ignore
  }
  b.child(txt)
}

///|
fn Calendar::event_box(
  self : Calendar,
  u : Ui,
  e : Event,
  id : String,
  x : Float,
  y : Float,
  w : Float,
  h : Float,
) -> Div {
  let b = rect(x, y, w, h)
    .id(id)
    .rounded(5)
    .cursor_pointer()
    .overflow_hidden()
    .hover(s => s.bg(u.t.line))
  if self.cursor == Some(e.id) ||
    e.id == -1 ||
    (self.drag is Some(d) && d.source is Some(src) && src.id == e.id) {
    b.border(1.5).border_color(u.t.accent) |> ignore
  }
  b
}

///|
fn more(
  g : Grid,
  u : Ui,
  day : Int32,
  count : Int32,
  x : Float,
  y : Float,
  w : Float,
) -> Div {
  g.hits.push({ x, y, w, h: 20, target: More(day), })
  rect(x, y, w, 20)
  .id("more-\{day}-\{y}")
  .rounded(5)
  .cursor_pointer()
  .hover(s => s.bg(u.t.line))
  .flex_row()
  .items_center()
  .justify_center()
  .child(
    label(
      if w >= 62 {
        "+\{count} more"
      } else {
        "+\{count}"
      },
      11,
      u.t.text,
      weight=600,
    ),
  )
}

///|
/// 每周统一排列跨日事件。溢出链接按当天隐藏的事件计数。
fn Calendar::bars(
  self : Calendar,
  u : Ui,
  g : Grid,
  body : Div,
  first : Int32,
  y : Float,
  capacity : Int32,
  events : Array[Event],
) -> Unit {
  let last = first + g.cols - 1
  let shown = events.filter(e => {
    (g.row_h > 0 || e.span.all_day) &&
    e.span.start.day <= last &&
    e.span.last() >= first
  })
  if shown.is_empty() {
    return
  }
  let intervals = shown.map(e => {
    ((e.span.start.day - first).max(0), (e.span.last() - first + 1).min(g.cols))
  })
  let lanes = @civil.pack(intervals)
  let counts = Array::make(g.cols, 0)
  let cw = g.column()
  for i, e in shown {
    let (a, b) = intervals[i]
    let lane = lanes[i]
    if lane.lane >= capacity ||
      (lane.count > capacity && lane.lane == capacity - 1) {
      for j in a..<b {
        counts[j] += 1
      }
      continue
    }
    let ink = u.t.calendars[e.calendar]
    let x = f(a) * cw + 3
    let w = (f(b - a) * cw - 6).max(1)
    let top = y + f(lane.lane) * 22
    let chip = self
      .event_box(u, e, "bar-\{first}-\{e.id}", x, top, w, 20)
      .flex_row()
      .items_center()
      .gap(if w < 60 { 3 } else { 6 })
      .px(if w < 60 { 3 } else { 6 })
    let bar = e.span.all_day || e.span.last() > e.span.start.day
    if bar {
      chip.bg(ink.fill) |> ignore
      if e.span.start.day < first {
        chip.rounded_l(0) |> ignore
      }
      if e.span.last() > last {
        chip.rounded_r(0) |> ignore
      }
    }
    chip
    .child(mark(e.calendar, ink.dot))
    .child(
      label(
        e.title,
        if w < 80 {
          10
        } else {
          12
        },
        if bar {
          ink.label
        } else {
          u.t.fg
        },
        weight=500,
      ).flex_1(),
    )
    |> ignore
    if !bar && w > (if self.book.twelve { 133 } else { 104 }) {
      chip.child(
        label(self.clock(e.span.start.minute), 11, u.t.muted).flex_none(),
      )
      |> ignore
    }
    g.hits.push({ x, y: top, w, h: 20, target: Block(e, false), })
    body.child(chip) |> ignore
  }
  for j, n in counts {
    if n > 0 {
      body.child(
        more(
          g,
          u,
          first + j,
          n,
          f(j) * cw + 3,
          y + f(capacity - 1) * 22,
          (cw - 6).max(1),
        ),
      )
      |> ignore
    }
  }
}

///|
fn Calendar::month_grid(
  self : Calendar,
  u : Ui,
  x : Float,
  y : Float,
  w : Float,
  h : Float,
) -> Div {
  let t = u.t
  let head : Float = 34
  let height = (h - head).max(1)
  let row_h = (height / 5.5).clamp(min=80, max=155)
  let g : Grid = {
    x,
    y: y + head,
    w,
    h: height,
    cols: 7,
    first: self.week_top,
    row_h,
    all_h: 0,
    offset: self.offset,
    hits: [],
  }
  self.grid = Some(g)
  let cw = g.column()
  let outer = div().w(w).h(h).overflow_hidden()
  let headrow = rect(0, 0, w, head).border_t(1).border_color(t.line)
  for i in 0..<7 {
    let name = @store.weekdays[(self.book.first + i) % 7]
    headrow.child(
      rect(f(i) * cw, 0, cw, head)
      .flex_row()
      .items_center()
      .justify_center()
      .text_color(t.muted)
      .font_weight(600)
      .text_size(11)
      .child(if cw < 42 { name[:1].to_owned() } else { name }),
    )
    |> ignore
  }
  let body = rect(0, head, w, height).overflow_hidden()
  let rows = ((height + self.offset) / row_h).ceil().to_int()
  let events = self.preview_events(g.first, g.first + rows * 7 - 1)
  for j in 0..<rows {
    let first = g.first + j * 7
    let top = f(j) * row_h - self.offset
    for i in 0..<7 {
      let day = first + i
      let left = cw * f(i)
      let cell = rect(left, top, cw, row_h)
        .border_t(1)
        .border_color(t.line)
        .id("cell-\{day}")
        .hover(s => s.bg(t.line))
      if @civil.weekday(day) >= 5 {
        cell.bg(t.subtle) |> ignore
      }
      if legal(day) {
        let wide = date(day).day() == 1 && cw >= 58
        let width : Float = if wide { 54 } else { 22 }
        cell.child(
          rect((cw - width - 6).max(0), 5, width, 22)
          .flex_row()
          .justify_end()
          .cursor_pointer()
          .child(self.number(t, day, 22, wide~)),
        )
        |> ignore
        g.hits.push({
          x: left + (cw - width - 6).max(0),
          y: top + 5,
          w: width,
          h: 22,
          target: Drill(day),
        })
      }
      body.child(cell) |> ignore
    }
    self.bars(
      u,
      g,
      body,
      first,
      top + 32,
      ((row_h - 34) / 22).to_int().max(1),
      events,
    )
  }
  outer.child(headrow).child(body)
}

///|
fn Calendar::segment_label(self : Calendar, span : Span, day : Int32) -> String {
  guard span.segment(day) is Some((lo, hi)) else { return "All day" }
  let end = if hi == 1440 && self.book.twelve {
    "12:00 AM next day"
  } else {
    self.clock(hi)
  }
  "\{self.clock(lo)} – \{end}"
}

///|
fn Calendar::timed(
  self : Calendar,
  u : Ui,
  g : Grid,
  body : Div,
  day : Int32,
  left : Float,
  events : Array[Event],
) -> Unit {
  let segments : Array[(Int32, Int32)] = []
  let timed : Array[Event] = []
  // 布局和命中都要为短日程保留足够显示一行标题的高度。
  let min_height : Float = 18
  let min_minutes = (min_height * 60 / Hour).ceil().to_int()
  for e in events {
    if e.span.segment(day) is Some((lo, hi)) {
      timed.push(e)
      segments.push((lo, hi.max(lo + min_minutes)))
    }
  }
  let lanes = @civil.pack(segments)
  let cw = g.column()
  let max_cols = (cw / 55).to_int().clamp(min=1, max=2)
  let more_w = (cw * 0.46).clamp(min=20, max=32)
  let mut group_end = -1
  let mut hidden = 0
  let mut hidden_start = -1
  let mut hidden_end = -1
  for i, e in timed {
    let (lo, hi) = segments[i]
    let place = lanes[i]
    if place.count > max_cols {
      if lo >= group_end {
        // 统计重叠组中的所有隐藏事件，包括先后占用同一隐藏列的事件。
        hidden = 0
        group_end = hi
        for j in i..<segments.length() {
          let (start, end) = segments[j]
          if start >= group_end {
            break
          }
          group_end = group_end.max(end)
          if lanes[j].lane >= max_cols {
            if hidden == 0 {
              hidden_start = start
            }
            hidden += 1
            hidden_end = hidden_end.max(end)
          }
        }
        let badge_y = f(hidden_start) * Hour / 60 - g.offset
        let bottom = f(hidden_end) * Hour / 60 - g.offset
        if bottom > 0 && badge_y < g.h - g.all_h {
          let y = badge_y.max(0)
          body.child(
            more(g, u, day, hidden, left + cw - more_w, y + g.all_h, more_w)
            .top(y)
            .bg(u.t.field),
          )
          |> ignore
        }
      }
      if place.lane >= max_cols {
        continue
      }
    }
    let py = f(lo) * Hour / 60 - g.offset
    let h = (f(hi - lo) * Hour / 60 - 1).max(min_height)
    if py + h < 0 || py > g.h - g.all_h {
      continue
    }
    let overflow = place.count > max_cols &&
      lo < hidden_end &&
      hi > hidden_start
    let step = (cw - (if overflow { more_w } else { 1 })) /
      f(place.count.min(max_cols))
    let x = left + f(place.lane) * step + 2
    let w = (step - 3).max(3)
    let ink = u.t.calendars[e.calendar]
    let box = self
      .event_box(u, e, "time-\{day}-\{e.id}", x, py, w, h)
      .bg(ink.fill)
      .border_l(3)
      .border_color(ink.dot)
      .flex_col()
      .px(if w < 55 { 2 } else { 6 })
      .pt(if h > 34 { 4 } else { 1 })
    box.child(
      label(e.title, if w < 65 { 10 } else { 12 }, ink.label, weight=600),
    )
    |> ignore
    if h >= 38 && w > 38 {
      let text = if w >= (if self.book.twelve { 172 } else { 108 }) {
        self.segment_label(e.span, day)
      } else {
        self.clock(lo)
      }
      box.child(label(text, 11, ink.label)) |> ignore
    }
    let top = py + g.all_h
    g.hits.push({
      x,
      y: top.max(g.all_h),
      w,
      h: h + py.min(0),
      target: Block(e, false),
    })
    if e.span.last() == day {
      box.child(div().absolute().bottom(0).h(6).w_full().cursor(ResizeRow))
      |> ignore
      g.hits.push({
        x,
        y: (top + h - 6).max(g.all_h),
        w,
        h: (h + py.min(0)).min(6),
        target: Block(e, true),
      })
    }
    body.child(box) |> ignore
  }
}

///|
fn Calendar::time_grid(
  self : Calendar,
  u : Ui,
  x : Float,
  y : Float,
  w : Float,
  h : Float,
) -> Div {
  let t = u.t
  let head : Float = if w < 550 { 44 } else { 40 }
  let gutter : Float = if w < 550 {
    42
  } else if self.book.twelve {
    76
  } else {
    52
  }
  let cols = if self.view == Day { 1 } else { 7 }
  let first = if cols == 1 {
    self.day
  } else {
    @civil.week(self.day, self.book.first)
  }
  let events = self.preview_events(first, first + cols - 1)
  let whole = events.filter(e => e.span.all_day)
  let slots = @civil.pack(whole.map(e => (e.span.start.day, e.span.last() + 1)))
  let capacity = slots
    .fold(init=1, (n, s) => n.max(s.count))
    .min(if h < 360 { 1 } else { 3 })
  let all_h = f(capacity) * 22 + 8
  let height = (h - head - all_h).max(1)
  let now_col = self.now.day - first
  if self.time_y < 0 {
    self.time_y = if now_col >= 0 && now_col < cols {
      f(self.now.minute) * Hour / 60 - height / 3
    } else {
      8 * Hour
    }
  }
  self.time_y = self.time_y.clamp(min=0, max=(Hour * 24 - height).max(0))
  let g : Grid = {
    x: x + gutter,
    y: y + head,
    w: (w - gutter).max(1),
    h: height + all_h,
    cols,
    first,
    row_h: 0,
    all_h,
    offset: self.time_y,
    hits: [],
  }
  self.grid = Some(g)
  let cw = g.column()
  let outer = div().w(w).h(h).overflow_hidden().border_color(t.line)
  let header = rect(0, 0, w, head).border_t(1).border_color(t.line)
  let all = rect(gutter, head, g.w, all_h).border_t(1).border_color(t.line)
  let body = rect(gutter, head + all_h, g.w, height).overflow_hidden()
  let ruler = rect(0, head + all_h, gutter, height).overflow_hidden()
  for i in 0..<cols {
    let day = first + i
    if !legal(day) {
      continue
    }
    let left = f(i) * cw
    let name = @store.weekdays[@civil.weekday(day)]
    let title = u
      .button("date-\{day}", (a, _, _) => a.show(Day, day), tab=false)
      .absolute()
      .left(gutter + left)
      .top(2)
      .w(cw)
      .h(head - 4)
      .gap(4)
    if cw < 68 {
      title.flex_col().gap(0) |> ignore
    }
    title
    .child(label(name, if cw < 68 { 11 } else { 13 }, t.muted))
    .child(self.number(t, day, 22))
    |> ignore
    header.child(title) |> ignore
  }
  self.bars(u, g, all, first, 4, capacity, whole)
  for i in 0..<24 {
    let top = f(i) * Hour - self.time_y
    if top < -8 || top >= height + 8 {
      continue
    }
    body.child(rect(0, top, g.w, 1).bg(t.line)) |> ignore
    let time = if self.book.twelve && gutter < 60 {
      "\{(i+11)%12+1}\{if i<12 {"am"} else {"pm"}}"
    } else {
      self.clock(i * 60)
    }
    ruler.child(
      rect(0, (top - 8).max(0), gutter - 6, 16)
      .flex_row()
      .items_center()
      .justify_end()
      .child(label(time, if gutter < 52 { 10 } else { 12 }, t.muted)),
    )
    |> ignore
  }
  for i in 0..<cols {
    self.timed(u, g, body, first + i, f(i) * cw, events)
  }
  if now_col >= 0 && now_col < cols {
    let top = f(self.now.minute) * Hour / 60 - self.time_y
    body.child(
      rect(f(now_col) * cw, top, cw, 2)
      .bg(t.accent)
      .child(rect(0, -3, 8, 8).rounded(4).bg(t.accent)),
    )
    |> ignore
  }
  outer
  .child(header)
  .child(
    rect(0, head, gutter, all_h)
    .border_t(1)
    .border_color(t.line)
    .flex_row()
    .items_center()
    .justify_center()
    .child(label("All day", 10, t.muted)),
  )
  .child(all)
  .child(ruler)
  .child(body)
}
