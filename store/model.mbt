///|
pub let names : Array[String] = ["Work", "Personal", "Side project"]

///|
pub let modes : Array[String] = ["light", "dark", "system"]

///|
pub let neutrals : Array[String] = ["Cool", "Neutral", "Warm"]

///|
pub let weekdays : Array[String] = [
  "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun",
]

///|
let colors : Array[String] = [
  "Red", "Orange", "Amber", "Green", "Teal", "Blue", "Violet", "Pink",
]

///|
let accents : Array[String] = [
  "Red", "Orange", "Green", "Teal", "Blue", "Indigo", "Violet", "Pink",
]

///|
/// 索引 0 表示强调色，其余索引为日历编号加一。
let hues : Array[Array[Int32]] = [
  [29, 48, 150, 190, 258, 278, 302, 350],
  [29, 55, 80, 152, 195, 265, 300, 350],
]

///|
pub(all) struct Appearance {
  mut mode : Int32
  mut neutral : Int32
  swatches : Array[Int32]
}

///|
pub fn Appearance::default() -> Appearance {
  { mode: 2, neutral: 0, swatches: [0, 5, 3, 2], }
}

///|
pub fn Appearance::conflict(
  self : Appearance,
  role : Int32,
  choice : Int32,
) -> String? {
  let hue = hues[role.min(1)][choice]
  for i, current in self.swatches {
    if i == role {
      continue
    }
    let diff = (hue - hues[i.min(1)][current]).abs()
    if diff <= 15 || diff >= 345 {
      return Some(if i == 0 { "the accent" } else { names[i - 1] })
    }
  }
  None
}

///|
/// 修复文件时尽量保留有效的自定义颜色。
fn Appearance::repair(self : Appearance) -> Unit {
  let original = self.swatches.copy()
  let defaults = Appearance::default().swatches
  for n in 0..<=4 {
    for mask in 0..<16 {
      if mask.popcnt() != n {
        continue
      }
      for i in 0..<4 {
        self.swatches[i] = if (mask & (1 << i)) == 0 {
          original[i]
        } else {
          defaults[i]
        }
      }
      let mut valid = true
      for i, c in self.swatches {
        if self.conflict(i, c) is Some(_) {
          valid = false
          break
        }
      }
      if valid {
        return
      }
    }
  }
}

///|
#derive(Eq)
pub(all) struct Event {
  id : Int32
  title : String
  calendar : Int32
  span : @civil.Span
  notes : String
}

///|
pub(all) struct Book {
  events : Array[Event]
  visible : Array[Bool]
  mut first : Int32
  mut twelve : Bool
  mut appearance : Appearance
}

///|
pub fn Book::new() -> Book {
  {
    events: [],
    visible: [true, true, true],
    first: 0,
    twelve: false,
    appearance: Appearance::default(),
  }
}

///|
pub fn Book::next_id(self : Book) -> Int32 {
  let n = self.events.fold(init=0, (max_id, e) => max_id.max(e.id))
  if n < 2147483647 {
    return n + 1
  }
  let mut id = 1
  while self.events.any(e => e.id == id) {
    id += 1
  }
  id
}

///|
pub fn Book::shown(self : Book, first : Int32, last : Int32) -> Array[Event] {
  let shown = self.events.filter(e => {
    self.visible[e.calendar] &&
    e.span.start.day <= last &&
    e.span.last() >= first
  })
  shown.sort_by((a, b) => {
    let c = Compare::compare(a.span.start, b.span.start)
    if c == 0 {
      Compare::compare(b.span.end, a.span.end)
    } else {
      c
    }
  })
  shown
}

///|
pub fn Book::next_up(self : Book, now : @civil.Stamp) -> Event? {
  let mut next : Event? = None
  for event in self.events {
    if !self.visible[event.calendar] ||
      event.span.all_day ||
      event.span.start < now {
      continue
    }
    if next is Some(prev) && prev.span.start <= event.span.start {
      continue
    }
    next = Some(event)
  }
  next
}

///|
pub fn Book::apply(self : Book, before : Event?, after : Event?) -> Unit {
  if before is Some(e) {
    if self.events.search_by(item => item.id == e.id) is Some(i) {
      if after is Some(event) {
        self.events[i] = event
      } else {
        self.events.remove(i) |> ignore
      }
    }
  } else if after is Some(e) {
    self.events.push(e)
  }
}
