///|
/// 结束时间不包含在区间内，全天日程从午夜起到次日或之后的午夜止。
#derive(Eq)
pub(all) struct Span {
  start : Stamp
  end : Stamp
  all_day : Bool
}

///|
pub fn whole_days(first : Int32, last : Int32) -> Span {
  {
    start: { day: first, minute: 0, },
    end: { day: last + 1, minute: 0, },
    all_day: true,
  }
}

///|
pub fn Span::last(self : Span) -> Int32 {
  if self.end.minute == 0 {
    self.end.day - 1
  } else {
    self.end.day
  }
}

///|
pub fn Span::valid(self : Span) -> Bool {
  self.start < self.end &&
  self.start.day >= FirstDay &&
  self.last() <= LastDay &&
  self.start.minute >= 0 &&
  self.start.minute < 1440 &&
  self.end.minute >= 0 &&
  self.end.minute < 1440 &&
  (!self.all_day || (self.start.minute == 0 && self.end.minute == 0))
}

///|
pub fn Span::touches(self : Span, day : Int32) -> Bool {
  day >= self.start.day && day <= self.last()
}

///|
pub fn Span::segment(self : Span, day : Int32) -> (Int32, Int32)? {
  guard !self.all_day && self.touches(day) else { return None }
  Some(
    (
      if day == self.start.day {
        self.start.minute
      } else {
        0
      },
      if day == self.end.day {
        self.end.minute
      } else {
        1440
      },
    ),
  )
}

///|
pub fn Span::shift(self : Span, days : Int32) -> Span {
  {
    ..self,
    start: { ..self.start, day: self.start.day + days, },
    end: { ..self.end, day: self.end.day + days, },
  }
}

///|
/// 日期格没有分钟值。时间网格的底边取值为 1440。
#derive(Eq)
pub(all) struct Slot {
  day : Int32
  minute : Int32?
}

///|
pub(all) enum Gesture {
  Create
  Move(Span)
  Resize(Span)
}

///|
pub fn Slot::same_cell(self : Slot, other : Slot) -> Bool {
  self.day == other.day &&
  self.minute.map(m => m / 15) == other.minute.map(m => m / 15)
}

///|
/// 始终用拖动起点计算预览，避免多次取整积累误差。
pub fn Gesture::preview(self : Gesture, from : Slot, to : Slot) -> Span? {
  guard !from.same_cell(to) else { return None }
  let days = to.day - from.day
  let result : Span = match (self, from.minute, to.minute) {
    (Create, None, None) =>
      whole_days(from.day.min(to.day), from.day.max(to.day))
    (Create, Some(a), Some(b)) => {
      let b = if days < 0 { 0 } else if days > 0 { 1440 } else { b }
      let lo = (a.min(b) / 15 * 15).min(1425)
      let hi = ((a.max(b) + 14) / 15 * 15).max(lo + 15)
      let start : Stamp = { day: from.day, minute: lo, }
      { start, end: start.plus(hi - lo), all_day: false, }
    }
    (Move(span), Some(a), Some(b)) => {
      let target = span.shift(days)
      let delta = b - a
      let minute = target.start.plus(delta).minute
      let snap = delta + (minute + 7) / 15 * 15 - minute
      { ..target, start: target.start.plus(snap), end: target.end.plus(snap), }
    }
    (Move(_), None, Some(_)) => {
      let start : Stamp = { day: to.day, minute: 540, }
      { start, end: start.plus(60), all_day: false, }
    }
    (Move(span), Some(_), None) =>
      whole_days(span.start.day + days, span.last() + days)
    (Move(span), None, None) => span.shift(days)
    (Resize(span), Some(_), Some(b)) => {
      let base : Stamp = { day: to.day, minute: 0, }
      let end = base.plus((b + 7) / 15 * 15)
      let earliest = span.start.plus(15)
      { ..span, end: if end < earliest { earliest } else { end }, }
    }
    _ => return None
  }
  if result.valid() {
    Some(result)
  } else {
    None
  }
}
