///|
test "leap years, pre-epoch weekdays and requested day through February" {
  let jan = @civil.parse_date("2024-01-31").unwrap()
  let feb = @civil.shift(jan, 1)
  assert_eq(@civil.date(feb).to_string(), "2024-02-29")
  assert_eq(
    @civil.date(@civil.shift(feb, 1, wanted=31)).to_string(),
    "2024-03-31",
  )
  assert_true(@civil.parse_date("1900-02-29") is None)
  assert_eq(@civil.weekday(@civil.FirstDay), 0)
  assert_eq(@civil.week(-5, 6), -11)
  assert_eq(@civil.shift(@civil.LastDay, 1), @civil.LastDay)
  let last = @civil.whole_days(@civil.LastDay, @civil.LastDay)
  assert_true(@civil.parse_stamp(last.end.iso()) == Some(last.end))
}

///|
test "AM, PM and exclusive midnight" {
  assert_eq(@civil.parse_time("12:00 AM", twelve=true), Some(0))
  assert_eq(@civil.parse_time("12:30pm"), Some(750))
  assert_true(@civil.parse_time("3:10", twelve=true) is None)
  assert_true(@civil.parse_time("24:00") is None)
  let start : @civil.Stamp = { day: 1, minute: 1410, }
  let span : @civil.Span = { start, end: start.plus(30), all_day: false, }
  assert_true(span.segment(1) == Some((1410, 1440)))
  assert_true(span.segment(2) is None)
}

///|
test "reverse drag, midnight movement, row conversion and resize minimum" {
  let grid = (day, minute) => @civil.Slot::{ day, minute: Some(minute), }
  let make : @civil.Gesture = Create
  let span = make.preview(grid(2, 89), grid(2, 44)).unwrap()
  assert_true(span.segment(2) == Some((30, 90)))
  let drag : @civil.Gesture = Move(span)
  let shifted = drag.preview(grid(2, 65), grid(2, 5)).unwrap()
  assert_true(shifted.segment(1) == Some((1410, 1440)))
  assert_true(shifted.segment(2) == Some((0, 30)))
  let row : @civil.Slot = { day: 3, minute: None, }
  assert_true(drag.preview(grid(2, 65), row) == Some(@civil.whole_days(3, 3)))
  let resize : @civil.Gesture = Resize(span)
  assert_true(
    resize.preview(grid(2, 89), grid(2, 10)).unwrap().segment(2) ==
    Some((30, 45)),
  )
  assert_true(resize.preview(grid(2, 89), row) is None)
  assert_true(make.preview(grid(2, 31), grid(2, 44)) is None)
}

///|
test "columns span transitive overlaps and collapse at a shared boundary" {
  let p = @civil.pack([(10, 30), (15, 25), (25, 40), (30, 35), (40, 55)])
  assert_eq(p.map(x => x.lane), [0, 1, 1, 0, 0])
  assert_eq(p.map(x => x.count), [2, 2, 2, 2, 1])
}
