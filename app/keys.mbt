///|
fn Calendar::escape(self : Calendar, w : Window, cx : Cx) -> Unit {
  if self.draft is Some(d) && d.picker is Some(i) {
    d.picker = None
    d.fields[i].read(cx.app()).focus_handle().focus(w)
  } else if self.draft is Some(_) || self.agenda is Some(_) {
    self.dismiss(w, cx)
  } else if self.drag is Some(_) {
    self.stop_drag()
  } else if self.mini_picker is Some(_) {
    self.mini_picker = None
  } else if self.drawer {
    self.drawer = false
  } else if self.settings {
    self.settings = false
  } else {
    self.year_stop = None
    self.cursor = None
    self.root_focus.focus(w)
  }
}

///|
fn arrow(key : String, step : Int32) -> Int32 {
  match key {
    "left" => -1
    "right" => 1
    "up" => -step
    "down" => step
    _ => 0
  }
}

///|
fn Calendar::picker_key(
  self : Calendar,
  d : Draft,
  i : Int32,
  key : String,
  w : Window,
  cx : Cx,
) -> Unit {
  if key == "enter" || key == "space" {
    let value = if i < 3 {
      date(d.shown).to_string()
    } else {
      self.clock(d.minute)
    }
    d.pick(i, value, w, cx)
    return
  }
  if i < 3 {
    let day = match key {
      "home" => @civil.month(d.shown)
      "end" => @civil.month(d.shown) + date(d.shown).days_in_month() - 1
      "pageup" => @civil.shift(d.shown, -1)
      "pagedown" => @civil.shift(d.shown, 1)
      _ => d.shown + arrow(key, 7)
    }
    d.shown = day.clamp(min=@civil.FirstDay, max=@civil.LastDay)
  } else {
    let minute = match key {
      "home" => 0
      "end" => 1425
      "pageup" => d.minute - 120
      "pagedown" => d.minute + 120
      _ => d.minute + arrow(key, 1) * 15
    }
    d.minute = minute.clamp(min=0, max=1425)
    d.times.scroll_to(f((d.minute / 15 - 3).max(0)) * 34)
  }
}

///|
fn YearStop::step(self : YearStop, key : String, first : Int32) -> YearStop? {
  let d = self.day
  let m = date(d).month()
  let start = @civil.month(d)
  let last = start + date(d).days_in_month() - 1
  let week = @civil.week(d, first)
  if self.title {
    let delta = match key {
      "home" => 1 - m
      "end" => 12 - m
      "pageup" | "left" => if m > 1 { -1 } else { 0 }
      "pagedown" | "right" => if m < 12 { 1 } else { 0 }
      "up" | "down" => 0
      _ => return None
    }
    return Some({ day: @civil.shift(start, delta), title: key != "down", })
  }
  if key == "up" && week <= start {
    return Some({ day: start, title: true, })
  }
  let next = match key {
    "home" => week.max(start)
    "end" => (week + 6).min(last)
    "pageup" => if m > 1 { @civil.shift(d, -1) } else { d }
    "pagedown" => if m < 12 { @civil.shift(d, 1) } else { d }
    _ => {
      let n = arrow(key, 7)
      if n == 0 {
        return None
      }
      let year = @civil.shift(start, 1 - m)
      (d + n).clamp(min=year, max=year + date(d).days_in_year() - 1)
    }
  }
  Some({ day: next, title: false, })
}

///|
fn Calendar::move_cursor(
  self : Calendar,
  key : String,
  w : Window,
  cx : Cx,
) -> Bool {
  let direction = arrow(key, 7)
  let activate = key == "enter" || key == "space"
  if self.mini_picker is Some(d) {
    if activate {
      self.jump(@civil.shift(d, 0, wanted=self.wanted), keep=true)
    } else {
      let n = match key {
        "home" => 1 - date(d).month()
        "end" => 12 - date(d).month()
        "pageup" => -12
        "pagedown" => 12
        _ => arrow(key, 3)
      }
      self.mini_picker = Some(@civil.shift(d, n))
    }
    return true
  }
  if self.mini_focus.is_focused(w) {
    if activate {
      self.jump(self.mini)
      self.grid_focus.focus(w)
      return true
    }
    if direction != 0 {
      self.mini = (self.mini + direction).clamp(
        min=@civil.FirstDay,
        max=@civil.LastDay,
      )
      return true
    }
  }
  guard self.grid_focus.is_focused(w) else { return false }
  if self.view == Year {
    let stop = self.year_stop.unwrap_or({ day: self.day, title: false, })
    if activate {
      self.show(if stop.title { Month } else { Day }, stop.day)
      return true
    }
    guard stop.step(key, self.book.first) is Some(next) else { return false }
    self.year_stop = Some(next)
    let width = w.viewport_size().0
    let cols = year_columns(main_width(width))
    let row = (date(next.day).month() - 1) / cols
    self.year_scroll.scroll_to(f(row) * 184)
    return true
  }
  guard self.grid is Some(g) && (direction != 0 || activate) else {
    return false
  }
  let first = if self.view == Month { @civil.month(self.day) } else { g.first }
  let last = if self.view == Month {
    first + date(first).days_in_month() - 1
  } else {
    first + g.cols - 1
  }
  let events = self.book.shown(first, last)
  let current = events.search_by(e => Some(e.id) == self.cursor)
  if activate {
    if current is Some(i) {
      self.open(events[i], false, w, cx)
    }
    return true
  }
  let index = if direction > 0 {
    current.unwrap_or(-1) + 1
  } else {
    current.unwrap_or(events.length()) - 1
  }
  guard index >= 0 && index < events.length() else {
    return direction.abs() != 1
  }
  let event = events[index]
  self.cursor = Some(event.id)
  if self.view == Month {
    let row = f(event.span.start.day.max(first) - g.first) / 7
    let y = row.floor() * g.row_h - g.offset
    if y < 0 || y + g.row_h > g.h {
      self.scroll_grid(y) |> ignore
    }
  } else if !event.span.all_day {
    self.time_y = (f(event.span.start.minute) * Hour / 60 - 40).max(0)
  }
  true
}

///|
fn Calendar::key(
  self : Calendar,
  e : @ui.KeyDownEvent,
  w : Window,
  cx : Cx,
) -> Unit {
  let mods = e.keystroke.modifiers
  let key = e.keystroke.key.to_lower()
  if key == "escape" {
    self.escape(w, cx)
    return
  }
  if self.draft is Some(d) {
    if d.picker is Some(i) && mods == @ui.Modifiers::none() {
      if !e.is_held || arrow(key, 1) != 0 {
        self.picker_key(d, i, key, w, cx)
      }
    } else if key == "enter" &&
      !mods.shift &&
      !mods.alt &&
      !e.is_held &&
      d.picker is None {
      self.submit(w, cx)
    }
    return
  }
  if self.agenda is Some(_) || self.blocked || self.drag is Some(_) {
    return
  }
  if (mods.platform || mods.control) && !mods.alt && !e.is_held {
    if key == "z" {
      self.replay(!mods.shift)
    } else if key == "y" {
      self.replay(false)
    }
    return
  }
  if mods != @ui.Modifiers::none() || self.settings {
    return
  }
  if e.is_held && arrow(key, 1) == 0 {
    return
  }
  if self.move_cursor(key, w, cx) {
    return
  }
  match key {
    "t" => self.jump(self.now.day)
    "n" => self.new_event(self.at(self.day), w, cx)
    "d" => self.show(Day, self.day)
    "w" => self.show(Week, self.day)
    "m" => self.show(Month, self.day)
    "y" => self.show(Year, self.day)
    "left" => self.step(-1)
    "right" => self.step(1)
    _ => ()
  }
}
