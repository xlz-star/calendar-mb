///|
#derive(Eq)
priv enum View {
  Day
  Week
  Month
  Year
}

///|
priv struct Change {
  before : Event?
  after : Event?
}

///|
priv struct YearStop {
  day : Int32
  title : Bool
}

///|
priv struct Calendar {
  mut book : Book
  dir : String?
  mut now : Stamp
  mut day : Int32
  mut wanted : Int32
  mut view : View
  mut mini : Int32
  mut mini_picker : Int32?
  mut drawer : Bool
  mut settings : Bool
  mut draft : Draft?
  mut agenda : (Int32, Point)?
  mut notice : String
  mut blocked : Bool
  mut unsaved : Bool
  mut toast : @ui.Timer?
  mut cursor : Int32?
  mut year_stop : YearStop?
  mut week_top : Int32
  mut offset : Float
  mut time_y : Float
  mut drag : Drag?
  mut grid : Grid?
  mut edge : @ui.Timer?
  history : Array[Change]
  future : Array[Change]
  retired : Array[@ui.Entity[@ui.TextInput]]
  root_focus : @ui.FocusHandle
  grid_focus : @ui.FocusHandle
  mini_focus : @ui.FocusHandle
  side_scroll : @ui.ScrollHandle
  year_scroll : @ui.ScrollHandle
  settings_scroll : @ui.ScrollHandle
  list_scroll : @ui.ScrollHandle
}

///|
fn Calendar::new(now : Stamp, dir : String?, cx : Cx) -> Calendar {
  {
    book: Book::new(),
    dir,
    now,
    day: now.day,
    wanted: date(now.day).day(),
    view: Month,
    mini: now.day,
    mini_picker: None,
    drawer: false,
    settings: false,
    draft: None,
    agenda: None,
    notice: "",
    blocked: false,
    unsaved: false,
    toast: None,
    cursor: None,
    year_stop: None,
    week_top: @civil.week(@civil.month(now.day), 0),
    offset: 0,
    time_y: -1,
    drag: None,
    grid: None,
    edge: None,
    history: [],
    future: [],
    retired: [],
    root_focus: cx.focus_handle(),
    grid_focus: cx.focus_handle().tab_stop(true),
    mini_focus: cx.focus_handle().tab_stop(true),
    side_scroll: @ui.ScrollHandle::new(),
    year_scroll: @ui.ScrollHandle::new(),
    settings_scroll: @ui.ScrollHandle::new(),
    list_scroll: @ui.ScrollHandle::new(),
  }
}

///|
fn Calendar::load(self : Calendar) -> Unit {
  guard self.dir is Some(dir) else {
    self.notice = "No configuration directory. Changes only last until you quit."
    return
  }
  let (book, warning) = @store.load(dir) catch {
    err => {
      self.notice = "Cannot load calendar. Editing paused to protect your data. \{err}"
      self.blocked = true
      return
    }
  }
  self.blocked = false
  self.book = book
  self.notice = warning.unwrap_or("")
  self.jump(self.day)
}

///|
fn Calendar::save(self : Calendar) -> Unit {
  guard self.dir is Some(dir) && !self.blocked else { return }
  self.book.save(dir) catch {
    err => {
      self.unsaved = true
      self.notice = "Changes not saved. \{err}"
      return
    }
  }
  if self.unsaved {
    self.notice = ""
    self.unsaved = false
  }
}

///|
fn Calendar::edit(self : Calendar, before : Event?, after : Event?) -> Unit {
  if self.blocked || before == after {
    return
  }
  self.clear_toast()
  self.book.apply(before, after)
  self.history.push({ before, after, })
  self.future.clear()
  self.cursor = after.map(e => e.id)
  self.save()
}

///|
fn Calendar::replay(self : Calendar, undo : Bool) -> Unit {
  let src = if undo { self.history } else { self.future }
  guard src.pop() is Some(change) else { return }
  if undo {
    self.book.apply(change.after, change.before)
    self.future.push(change)
  } else {
    self.book.apply(change.before, change.after)
    self.history.push(change)
  }
  self.cursor = None
  self.clear_toast()
  self.save()
}

///|
fn Calendar::clear_toast(self : Calendar) -> Unit {
  if self.toast is Some(timer) {
    timer.cancel()
    self.toast = None
  }
}

///|
fn Calendar::jump(self : Calendar, day : Int32, keep~ : Bool = false) -> Unit {
  self.day = day.clamp(min=@civil.FirstDay, max=@civil.LastDay)
  if !keep {
    self.wanted = date(self.day).day()
  }
  self.mini = self.day
  self.mini_picker = None
  self.week_top = @civil.week(@civil.month(self.day), self.book.first)
  self.offset = 0
  self.time_y = -1
  self.year_scroll.scroll_to(0)
  self.year_stop = None
  self.cursor = None
  self.drawer = false
  self.settings = false
  self.agenda = None
  self.stop_drag()
}

///|
fn Calendar::show(self : Calendar, view : View, day : Int32) -> Unit {
  self.view = view
  self.jump(day)
}

///|
fn Calendar::step(self : Calendar, n : Int32) -> Unit {
  match self.view {
    Day => self.jump(self.day + n)
    Week => self.jump(self.day + n * 7)
    Month => self.jump(@civil.shift(self.day, n, wanted=self.wanted), keep=true)
    Year =>
      self.jump(@civil.shift(self.day, n * 12, wanted=self.wanted), keep=true)
  }
}

///|
fn Calendar::at(self : Calendar, day : Int32) -> Span {
  let hour = if self.now.day == day {
    (self.now.minute / 60 + 1).min(23)
  } else {
    9
  }
  let start : Stamp = { day, minute: hour * 60, }
  { start, end: start.plus(60), all_day: false, }
}

///|
fn Calendar::clock(self : Calendar, minute : Int32) -> String {
  @civil.clock(minute, twelve=self.book.twelve)
}

///|
fn Calendar::first_calendar(self : Calendar) -> Int32? {
  self.book.visible.search_by(b => b)
}

///|
fn Calendar::new_event(
  self : Calendar,
  span : Span,
  w : Window,
  cx : Cx,
) -> Unit {
  guard self.first_calendar() is Some(calendar) else {
    self.notice = "Turn on at least one calendar to add an event."
    return
  }
  self.open(
    { id: self.book.next_id(), title: "", calendar, span, notes: "", },
    true,
    w,
    cx,
  )
}

///|
fn utc_now() -> Stamp {
  let minutes = @env.now() / 60000UL
  { day: (minutes / 1440UL).to_int(), minute: (minutes % 1440UL).to_int(), }
}

///|
fn Calendar::update_clock(self : Calendar, now : Stamp) -> Unit {
  let old = self.now.day
  self.now = now
  if old != now.day && self.day == old && self.drag is None {
    self.day = now.day
    self.wanted = date(now.day).day()
    if @civil.month(self.mini) == @civil.month(old) {
      self.mini = now.day
    }
    if @civil.month(now.day) != @civil.month(old) {
      self.week_top = @civil.week(@civil.month(now.day), self.book.first)
      self.offset = 0
    }
    self.year_stop = None
  }
}

///|
fn Calendar::refresh(self : Calendar, cx : Cx) -> Unit {
  let now = @civil.today() catch { _ => utc_now() }
  if now != self.now {
    self.update_clock(now)
    cx.notify()
  }
}

///|
fn tick(cx : Cx) -> Unit {
  cx.after(30000, (a, cx) => {
    a.refresh(cx)
    tick(cx)
  })
  |> ignore
}

///|
pub fn mount(window : Window, app : @ui.App) -> Unit {
  let root = app.new_entity(cx => {
    let mut utc = false
    let now = @civil.today() catch {
      _ => {
        utc = true
        utc_now()
      }
    }
    let a = Calendar::new(now, @store.directory(), cx)
    a.load()
    if utc && a.notice == "" {
      a.notice = "Local time zone unavailable. Showing UTC."
    }
    tick(cx)
    a
  })
  window.set_root(root)
  root.read(app).root_focus.focus(window)
  window.observe_active((active, _, app) => {
    root.update(app, (a, c) => {
      if active {
        a.refresh(c)
      } else if a.drag is Some(_) {
        a.stop_drag()
        c.notify()
      }
    })
  })
  |> ignore
}
