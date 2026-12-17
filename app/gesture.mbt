///|
/// 命中区域与绘制元素使用相同的局部坐标。
priv enum Target {
  More(Int32)
  Block(Event, Bool)
  Drill(Int32)
}

///|
priv struct Hit {
  x : Float
  y : Float
  w : Float
  h : Float
  target : Target
}

///|
priv struct Grid {
  x : Float
  y : Float
  w : Float
  h : Float
  cols : Int32
  first : Int32
  row_h : Float
  all_h : Float
  offset : Float
  hits : Array[Hit]
}

///|
priv struct Drag {
  from : Slot
  source : Event?
  mode : @civil.Gesture
  mut preview : Span?
  mut pointer : Point
}

///|
const Hour : Float = 44.0

///|
fn Grid::column(self : Grid) -> Float {
  self.w / f(self.cols)
}

///|
fn Grid::slot(self : Grid, p : Point, drag? : Drag) -> Slot? {
  let x = p.x - self.x
  let y = p.y - self.y
  let tracking = drag is Some(_) && self.row_h == 0
  if !tracking && (x < 0 || y < 0 || x >= self.w || y >= self.h) {
    return None
  }
  let col = (x / self.column()).to_int().clamp(min=0, max=self.cols - 1)
  let day = self.first +
    col +
    (if self.row_h > 0 {
      ((y + self.offset) / self.row_h).to_int() * 7
    } else {
      0
    })
  guard legal(day) else { return None }
  // 仅移动操作能将定时日程转成全天日程。新建和调整时长时，指针移出仍按时间轴计算。
  let on_ruler = match drag {
    Some(d) if d.from.minute is Some(_) => !(d.mode is Move(_)) || y < 0
    _ => false
  }
  let minute = if self.row_h > 0 || (y < self.all_h && !on_ruler) {
    None
  } else {
    let m = ((y - self.all_h + self.offset) * 60 / Hour).to_int()
    if m >= 1440 && !tracking {
      return None
    }
    Some(m.clamp(min=0, max=1440))
  }
  Some({ day, minute, })
}

///|
fn Grid::target(self : Grid, p : Point) -> Target? {
  let x = p.x - self.x
  let y = p.y - self.y
  for i = self.hits.length() - 1; i >= 0; i = i - 1 {
    let h = self.hits[i]
    if x >= h.x && y >= h.y && x < h.x + h.w && y < h.y + h.h {
      return Some(h.target)
    }
  }
  None
}

///|
fn legal(d : Int32) -> Bool {
  d >= @civil.FirstDay && d <= @civil.LastDay
}

///|
fn Calendar::stop_drag(self : Calendar) -> Unit {
  if self.edge is Some(t) {
    t.cancel()
    self.edge = None
  }
  self.drag = None
}

///|
fn Calendar::press(self : Calendar, p : Point, w : Window, cx : Cx) -> Unit {
  self.stop_drag()
  guard !self.blocked && self.grid is Some(g) && g.slot(p) is Some(from) else {
    return
  }
  self.mini_picker = None
  self.grid_focus.focus(w)
  let (source, mode) : (Event?, @civil.Gesture) = match g.target(p) {
    Some(More(day)) => {
      self.agenda = Some((day, p))
      self.list_scroll.scroll_to(0)
      cx.notify()
      return
    }
    Some(Drill(day)) => {
      self.show(Day, day)
      cx.notify()
      return
    }
    Some(Block(e, resize)) =>
      (Some(e), if resize { Resize(e.span) } else { Move(e.span) })
    None => {
      if self.first_calendar() is None {
        return
      }
      (None, Create)
    }
  }
  self.drag = Some({ from, source, mode, preview: None, pointer: p, })
}

///|
fn Calendar::follow(self : Calendar, p : Point, cx : Cx) -> Unit {
  guard self.grid is Some(g) && self.drag is Some(d) else { return }
  d.pointer = p
  let target = g.slot(p, drag=d)
  let preview = match target {
    Some(to) => d.mode.preview(d.from, to)
    None => None
  }
  if preview != d.preview {
    d.preview = preview
    cx.notify()
  }
  if self.edge is None &&
    preview is Some(_) &&
    g.row_h == 0 &&
    target is Some({ minute: Some(_), .. }) &&
    (p.y < g.y + g.all_h + 24 || p.y > g.y + g.h - 24) {
    self.edge = Some(
      cx.after(40, (a, c) => {
        a.edge = None
        guard a.drag is Some(d) && d.preview is Some(_) && a.grid is Some(area) else {
          return
        }
        let y = d.pointer.y - area.y
        guard area.slot(d.pointer, drag=d) is Some({ minute: Some(_), .. }) else {
          return
        }
        let dy : Float = if y < area.all_h + 24 {
          -10
        } else if y > area.h - 24 {
          10
        } else {
          0
        }
        if dy != 0 && a.scroll_grid(dy) {
          a.follow(d.pointer, c)
          c.notify()
        }
      }),
    )
  }
}

///|
fn Calendar::release(self : Calendar, p : Point, w : Window, cx : Cx) -> Unit {
  guard self.drag is Some(d) && self.grid is Some(g) else { return }
  self.stop_drag()
  cx.notify()
  guard g.slot(p, drag=d) is Some(to) else { return }
  if d.from.same_cell(to) {
    if d.source is Some(e) {
      self.open(e, false, w, cx)
      return
    }
    self.day = to.day
    self.mini = to.day
    self.wanted = date(to.day).day()
    self.cursor = None
    if w.click_count() >= 2 {
      let span = match to.minute {
        None => @civil.whole_days(to.day, to.day)
        Some(minute) => {
          let start : Stamp = {
            day: to.day,
            minute: (minute / 15 * 15).min(1425),
          }
          let length = if start.day == @civil.LastDay {
            (1440 - start.minute).min(60)
          } else {
            60
          }
          Span::{ start, end: start.plus(length), all_day: false, }
        }
      }
      self.new_event(span, w, cx)
    }
    return
  }
  guard d.mode.preview(d.from, to) is Some(span) else { return }
  if d.source is Some(e) {
    self.edit(Some(e), Some({ ..e, span, }))
  } else if self.first_calendar() is Some(calendar) {
    self.edit(
      None,
      Some({
        id: self.book.next_id(),
        title: "New event",
        calendar,
        span,
        notes: "",
      }),
    )
  } else {
    self.notice = "Turn on at least one calendar to add an event."
  }
}

///|
fn Calendar::scroll_grid(self : Calendar, dy : Float) -> Bool {
  guard self.grid is Some(g) else { return false }
  if g.row_h == 0 {
    let next = (self.time_y + dy).clamp(
      min=0,
      max=(Hour * 24 - g.h + g.all_h).max(0),
    )
    if next == self.time_y {
      return false
    }
    self.time_y = next
    self.grid = Some({ ..g, offset: next, })
  } else {
    let scroll = self.offset + dy
    let n = (scroll / g.row_h).floor().to_int()
    let first = @civil.week(@civil.FirstDay, self.book.first)
    let last = @civil.week(@civil.month(@civil.LastDay), self.book.first)
    let new_top = (self.week_top + 7 * n).clamp(min=first, max=last)
    self.offset = if new_top == last || new_top != self.week_top + 7 * n {
      0
    } else {
      scroll - f(n) * g.row_h
    }
    self.week_top = new_top
    // 包含月初第一天的周归入新月份，即使这一天是周末最后一天。
    let anchor = (new_top + 6 + (if self.offset > g.row_h / 2 { 7 } else { 0 })).clamp(
      min=@civil.FirstDay,
      max=@civil.LastDay,
    )
    self.day = @civil.shift(anchor, 0, wanted=self.wanted)
    self.mini = self.day
    self.grid = Some({ ..g, first: new_top, offset: self.offset, })
  }
  true
}

///|
fn Calendar::preview_events(
  self : Calendar,
  first : Int32,
  last : Int32,
) -> Array[Event] {
  let events = self.book.shown(first, last)
  if self.drag is Some(d) && d.preview is Some(span) {
    if d.source is Some(e) {
      if events.search_by(x => x.id == e.id) is Some(i) {
        events.remove(i) |> ignore
      }
      events.push({ ..e, span, })
    } else if self.first_calendar() is Some(calendar) {
      events.push({ id: -1, title: "New event", calendar, span, notes: "", })
    }
    events.sort_by((a, b) => Compare::compare(a.span.start, b.span.start))
  }
  events
}
