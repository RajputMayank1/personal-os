import { Card, CardTitle } from "@/components/ui";
import type { FitnessGoal } from "@/lib/fitness/data";
import { FitnessGoalForm } from "./goal-form";
import { FitnessPlan } from "./fitness-plan";

export function FitnessSection({ fitness, today }: { fitness: { goal: FitnessGoal; done: string[] } | null; today: string }) {
  return (
    <Card id="fitness" className="scroll-mt-20">
      <CardTitle>Fitness goal</CardTitle>
      {fitness ? (
        <FitnessPlan goal={fitness.goal} done={fitness.done} today={today} />
      ) : (
        <>
          <p className="mb-4 text-sm text-muted">
            Tell us what you want to achieve and by when. You&apos;ll get a simple home workout plan, no equipment needed, with an animated guide for every
            exercise.
          </p>
          <FitnessGoalForm today={today} />
        </>
      )}
    </Card>
  );
}
