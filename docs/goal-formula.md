# How the suggested goal is calculated

The goal can be set by hand, or suggested from body weight, workouts and weather. Every number below can be changed in Settings › Goal › Adjust the formula, and the app shows the calculation line by line (Settings › Goal › How today's goal is calculated).

> All goals and values are estimates, not medical advice.

## The formula

1. **Body weight × 35 ml per kg.** What adults take in from food and drinks together. Weight comes from Apple Health if allowed, otherwise from the weight you type in.
2. **Minus about 20 % from food.** About a fifth of daily water comes from food, so the app takes that part off.
3. **Plus workouts** (from Apple Health): 500 ml for the first hour, 75 % of that per hour for hours 2–3, then 50 %. Workouts add at most 2 l: meals bring back part of the loss, and drinking far more than you sweat isn't healthy.
4. **Plus weather** (today's highest temperature from Open-Meteo, optional and off by default):
   - Hot days: from 28 °C, 250 ml, rising evenly to 750 ml at 38 °C.
   - Cold days: up to 3 °C, 250 ml (the body makes more urine and you feel less thirsty).
5. **Overlap:** on a hot day with a workout, the larger extra counts fully and the smaller one half.
6. **Limits:** the extras stop at 2.5 l, and the suggested goal at 4.5 l. The result is rounded to 50 ml. On long or hot days, drink to thirst and add a little salt.

Example: 80 kg → 80 × 35 = 2800 ml, minus 20 % = 2240 ml, rounded to **2250 ml**.

Each day keeps its own goal (`DayGoal`), so a past day is always judged against the goal it had then.

## Counting drinks toward the goal

Each drink counts with a percentage. Automatic: non-alcoholic drinks count fully, alcoholic drinks count their non-alcohol part (a 5 % beer counts 95 %). The percentage can be set per drink or preset. The app never claims that a drink dehydrates you by a specific amount.

## Sources

- Mallett LJ et al. (2021). Total water intake by kilogram of body weight: Analysis of the Australian 2011 to 2013 National Nutrition and Physical Activity Survey. *Nutrition & Dietetics* 78(5):496–505. [doi:10.1111/1747-0080.12697](https://doi.org/10.1111/1747-0080.12697)
- EFSA Panel on Dietetic Products, Nutrition and Allergies (2010). Scientific Opinion on Dietary Reference Values for water. *EFSA Journal* 8(3):1459.
- Casa DJ et al. National Athletic Trainers' Association position statement: fluid replacement for the physically active.
- Orysiak J, Młynarczyk M, Bugajska J, Łastowiecka-Moras E (2025). Hydration of Workers in Thermal Environments—Practical Recommendation. *Nutrients* 18(1):64. [doi:10.3390/nu18010064](https://doi.org/10.3390/nu18010064)

Code: `SipSensei/Logic/GoalCalculator.swift` (tested in `GoalCalculatorTests`).
