import Link from "next/link";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, dateRange, formatLongDate, isISODate, localHour, localToday } from "@/lib/calc/dates";
import { caloriesByDay, dayTotals, mealForHour } from "@/lib/calc/nutrition";
import { getFood, getFoodGoals, getKitchen } from "@/lib/food-data";
import { aiAllowed } from "@/lib/pro";
import { aiEnabled } from "@/lib/ai/provider";
import { Card, CardTitle, PageHeader } from "@/components/ui";
import { AddSection } from "@/features/life/add-section";
import { MealForm, MealList } from "@/features/food/meal-form";
import { DrinkButtons, DrinkForm, DrinkList } from "@/features/food/drinks";
import { FastCard } from "@/features/food/fasting";
import { GroceryList, PantryForm, PantryList } from "@/features/food/kitchen";
import { FoodGoalsForm } from "@/features/food/goals-form";
import { CalorieBars, FoodTotals } from "@/features/food/summary";
import { getWeightGoalView } from "@/lib/weight-goal-data";
import { WeightGoalPanel } from "@/features/weight/weight-goal";

export const metadata = { title: "Food · Personal OS" };

export default async function FoodPage({ searchParams }: { searchParams: Promise<{ date?: string }> }) {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const q = (await searchParams).date;
  const date = q && isISODate(q) && q <= today ? q : today;
  const week = dateRange(addDays(date, -6), date);
  const [goals, food, kitchen, weightGoal] = await Promise.all([getFoodGoals(supabase, user.id), getFood(supabase, user.id, week[0], date), getKitchen(supabase, user.id), getWeightGoalView(supabase, user.id, today)]);
  const meals = food.meals.filter((m) => m.eaten_on === date);
  const drinks = food.drinks.filter((d) => d.drunk_on === date);
  const totals = dayTotals(meals, drinks, goals.caffeine_cutoff);
  const weekAlcohol = Math.round(food.drinks.reduce((s, d) => s + Number(d.alcohol_units ?? 0), 0) * 10) / 10;
  const ai = await aiAllowed(supabase, user);
  const proHint = !ai && aiEnabled();
  const nav = (d: string) => (d === today ? "/food" : `/food?date=${d}`);

  return (
    <div className="space-y-5">
      <PageHeader title="Food" sub="Meals, caffeine, alcohol, fasting and your kitchen" />

      <div className="flex items-center justify-between gap-2 text-sm">
        <Link href={nav(addDays(date, -1))} className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2">
          ← Earlier
        </Link>
        <span className="font-medium">{date === today ? "Today" : formatLongDate(date)}</span>
        {date < today ? (
          <Link href={nav(addDays(date, 1))} className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2">
            Later →
          </Link>
        ) : (
          <span className="w-[74px]" />
        )}
      </div>

      <Card>
        <FoodTotals t={totals} goals={goals} weekAlcohol={weekAlcohol} />
      </Card>

      <div className="grid gap-5 lg:grid-cols-2">
        <Card>
          <CardTitle>Meals</CardTitle>
          {meals.length ? <MealList meals={meals} ai={ai} /> : <p className="text-sm text-muted">Nothing logged {date === today ? "yet today" : "on this day"}.</p>}
          <AddSection label="Log a meal" startOpen={meals.length === 0}>
            <MealForm date={date} ai={ai} proHint={proHint} defaultMeal={date === today ? mealForHour(localHour(profile.timezone)) : "lunch"} />
          </AddSection>
        </Card>

        <div className="space-y-5">
          <Card>
            <CardTitle>Caffeine and alcohol</CardTitle>
            <DrinkButtons date={date} />
            <div className="mt-3">
              <DrinkList drinks={drinks} />
            </div>
            <AddSection label="Something else" startOpen={false}>
              <DrinkForm date={date} />
            </AddSection>
          </Card>
          <Card>
            <CardTitle>Fasting</CardTitle>
            <FastCard fasts={food.fasts} timeZone={profile.timezone} />
          </Card>
        </div>
      </div>

      <Card id="weight-goal">
        <CardTitle>Weight goal</CardTitle>
        <WeightGoalPanel view={weightGoal} today={today} />
      </Card>

      <Card>
        <CardTitle>Calories, last 7 days</CardTitle>
        <CalorieBars days={caloriesByDay(food.meals, week)} goal={goals.calories} />
      </Card>

      <div className="grid gap-5 lg:grid-cols-2">
        <Card id="grocery">
          <CardTitle>Grocery list</CardTitle>
          <GroceryList items={kitchen.grocery} />
        </Card>
        <Card id="pantry">
          <CardTitle>Pantry</CardTitle>
          {kitchen.pantry.length ? <PantryList items={kitchen.pantry} today={today} /> : <p className="text-sm text-muted">What&apos;s at home, how much is left and when it expires. Bought groceries can move here in one tap.</p>}
          <AddSection label="Add to pantry" startOpen={false}>
            <PantryForm />
          </AddSection>
        </Card>
      </div>

      <Card>
        <CardTitle>Goals</CardTitle>
        <FoodGoalsForm goals={goals} fromWeightGoal={!!weightGoal.goal} />
      </Card>
    </div>
  );
}
