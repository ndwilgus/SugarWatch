# Intermediate models

Empty on purpose. The first model that belongs here is the hard one:

**`int_basal_timeline`** — turning temp basal records into a continuous
insulin-delivery timeline.

Temp basals carry a `duration`, which makes them intervals rather than points,
and they overlap: a new temp basal issued before the previous one expires
truncates it, and a loop system issues them every few minutes. Getting from
that stream of overlapping, implicitly-cancelled intervals to "how much basal
insulin was actually delivered between 2:00 and 3:00am" is a real modelling
problem, and it is the prerequisite for anything that wants total insulin on
board.

The other one worth building here is **`int_meal_excursions`** — joining carb
entries to the glucose curve that follows them, which is an `ASOF JOIN` plus a
window, not an equijoin.
