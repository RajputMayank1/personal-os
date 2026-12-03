/**
 * Ready-made habits grouped by what they help with, and guided challenges that
 * add habits in phases. These are the app's own content: starting points that
 * show how a habit is set up (days, time of day, a small goal), which you can
 * change after adding.
 */
import type { Habit } from "@/lib/calc/habits";

export type HabitColor = "rose" | "orange" | "amber" | "lime" | "green" | "teal" | "sky" | "blue" | "violet" | "pink";
export type TimeOfDay = "any" | "morning" | "afternoon" | "evening";

export const HABIT_COLOR_IDS: HabitColor[] = ["rose", "orange", "amber", "lime", "green", "teal", "sky", "blue", "violet", "pink"];

/** Full class names, written out so Tailwind keeps them. */
export const HABIT_COLORS: Record<HabitColor, { dot: string; soft: string; text: string; border: string; fill: string }> = {
  rose: { dot: "bg-rose-500", soft: "bg-rose-500/12", text: "text-rose-600 dark:text-rose-400", border: "border-rose-500/40", fill: "bg-rose-500 text-white" },
  orange: { dot: "bg-orange-500", soft: "bg-orange-500/12", text: "text-orange-600 dark:text-orange-400", border: "border-orange-500/40", fill: "bg-orange-500 text-white" },
  amber: { dot: "bg-amber-500", soft: "bg-amber-500/14", text: "text-amber-600 dark:text-amber-400", border: "border-amber-500/40", fill: "bg-amber-500 text-white" },
  lime: { dot: "bg-lime-500", soft: "bg-lime-500/14", text: "text-lime-700 dark:text-lime-400", border: "border-lime-500/40", fill: "bg-lime-500 text-white" },
  green: { dot: "bg-emerald-500", soft: "bg-emerald-500/12", text: "text-emerald-600 dark:text-emerald-400", border: "border-emerald-500/40", fill: "bg-emerald-500 text-white" },
  teal: { dot: "bg-teal-500", soft: "bg-teal-500/12", text: "text-teal-600 dark:text-teal-400", border: "border-teal-500/40", fill: "bg-teal-500 text-white" },
  sky: { dot: "bg-sky-500", soft: "bg-sky-500/12", text: "text-sky-600 dark:text-sky-400", border: "border-sky-500/40", fill: "bg-sky-500 text-white" },
  blue: { dot: "bg-blue-500", soft: "bg-blue-500/12", text: "text-blue-600 dark:text-blue-400", border: "border-blue-500/40", fill: "bg-blue-500 text-white" },
  violet: { dot: "bg-violet-500", soft: "bg-violet-500/12", text: "text-violet-600 dark:text-violet-400", border: "border-violet-500/40", fill: "bg-violet-500 text-white" },
  pink: { dot: "bg-pink-500", soft: "bg-pink-500/12", text: "text-pink-600 dark:text-pink-400", border: "border-pink-500/40", fill: "bg-pink-500 text-white" },
};

export const colorOf = (c: string | null | undefined) => HABIT_COLORS[(c as HabitColor) in HABIT_COLORS ? (c as HabitColor) : "blue"];

export const TIMES: { id: TimeOfDay; label: string; emoji: string }[] = [
  { id: "any", label: "Anytime", emoji: "🕐" },
  { id: "morning", label: "Morning", emoji: "🌅" },
  { id: "afternoon", label: "Afternoon", emoji: "☀️" },
  { id: "evening", label: "Evening", emoji: "🌙" },
];

export type HabitTemplate = {
  id: string;
  name: string;
  emoji: string;
  kind: Habit["kind"];
  /** Day bits; every day when left out. */
  days?: number;
  time: TimeOfDay;
  goal?: { value: number; unit: string };
  /** For quit habits, a typical cost a day in rupees; the form lets you change it. */
  moneyPerDay?: number;
  /** One line on why it works or how to start small. */
  tip: string;
};

export type HabitCategory = {
  id: string;
  title: string;
  tagline: string;
  emoji: string;
  color: HabitColor;
  templates: HabitTemplate[];
};

const MON_WED_FRI = (1 << 1) | (1 << 3) | (1 << 5);
const SUNDAY = 1;
const WEEKDAYS = 62;

export const CATEGORIES: HabitCategory[] = [
  {
    id: "essentials",
    title: "Essentials",
    tagline: "Small acts that make every day better",
    emoji: "💛",
    color: "rose",
    templates: [
      { id: "water", name: "Drink 8 glasses of water", emoji: "💧", kind: "build", time: "any", goal: { value: 8, unit: "glasses" }, tip: "Keep a bottle on your desk. One glass with each meal is half the job." },
      { id: "make-bed", name: "Make my bed", emoji: "🛏️", kind: "build", time: "morning", tip: "A first win within a minute of waking up." },
      { id: "sunlight", name: "Morning sunlight", emoji: "🌤️", kind: "build", time: "morning", goal: { value: 10, unit: "min" }, tip: "Daylight soon after waking sets your body clock for better sleep tonight." },
      { id: "plan-day", name: "Plan my top 3 for the day", emoji: "📝", kind: "build", time: "morning", tip: "Pick three things. Anything more is a bonus." },
      { id: "floss", name: "Brush and floss at night", emoji: "🦷", kind: "build", time: "evening", tip: "Tie it to something you already do, like switching off the lights." },
      { id: "vitamins", name: "Take my vitamins", emoji: "💊", kind: "build", time: "morning", tip: "Leave them next to your breakfast plate." },
    ],
  },
  {
    id: "active",
    title: "Get active",
    tagline: "Move a little, every day",
    emoji: "🏃",
    color: "blue",
    templates: [
      { id: "walk", name: "Walk", emoji: "🚶", kind: "build", time: "any", goal: { value: 30, unit: "min" }, tip: "A walk after dinner counts, and helps your blood sugar too." },
      { id: "steps", name: "8,000 steps", emoji: "👟", kind: "build", time: "any", goal: { value: 8000, unit: "steps" }, tip: "Take calls on your feet and use the stairs." },
      { id: "stretch", name: "Stretch", emoji: "🤸", kind: "build", time: "morning", goal: { value: 5, unit: "min" }, tip: "Five minutes before your phone. Your back will thank you." },
      { id: "workout", name: "Work out", emoji: "🏋️", kind: "build", days: MON_WED_FRI, time: "evening", goal: { value: 30, unit: "min" }, tip: "Three days a week is plenty to start. Rest days are part of the plan." },
      { id: "yoga", name: "Yoga or surya namaskar", emoji: "🧘", kind: "build", time: "morning", goal: { value: 12, unit: "rounds" }, tip: "Start with 3 rounds and add one every few days." },
      { id: "pushups", name: "Push-ups", emoji: "💪", kind: "build", time: "any", goal: { value: 20, unit: "reps" }, tip: "Knee push-ups are fine. Do them in sets while the kettle boils." },
    ],
  },
  {
    id: "eat",
    title: "Eat and drink well",
    tagline: "Better fuel, one meal at a time",
    emoji: "🥗",
    color: "green",
    templates: [
      { id: "fruit", name: "Eat a fruit", emoji: "🍎", kind: "build", time: "afternoon", tip: "Swap the 4 pm biscuit for a fruit." },
      { id: "protein", name: "Protein with every meal", emoji: "🥚", kind: "build", time: "any", tip: "Dal, paneer, eggs, curd, chana: one on every plate." },
      { id: "home-cooked", name: "Eat home-cooked food", emoji: "🍲", kind: "build", time: "any", moneyPerDay: 150, tip: "Better for your body and your wallet. Set what a takeaway usually costs to see what you save." },
      { id: "no-sugar", name: "No added sugar", emoji: "🍬", kind: "quit", time: "any", tip: "Watch for chai sugar and packaged drinks. Fruit is fine." },
      { id: "no-junk", name: "No junk food", emoji: "🍔", kind: "quit", time: "any", moneyPerDay: 100, tip: "Keep it out of the house and it's out of your mind." },
      { id: "no-late-snack", name: "No eating after 9 pm", emoji: "🌙", kind: "quit", time: "evening", tip: "Brush your teeth early. It tells your brain the kitchen is closed." },
    ],
  },
  {
    id: "calm",
    title: "Ease stress",
    tagline: "Your mind deserves a break too",
    emoji: "🪷",
    color: "violet",
    templates: [
      { id: "meditate", name: "Meditate", emoji: "🧘", kind: "build", time: "morning", goal: { value: 5, unit: "min" }, tip: "Five minutes, eyes closed, counting breaths. Lost count? Start again. That's the practice." },
      { id: "breathe", name: "Box breathing", emoji: "🌬️", kind: "build", time: "any", goal: { value: 4, unit: "rounds" }, tip: "In 4, hold 4, out 4, hold 4. Use it before a hard conversation." },
      { id: "gratitude", name: "Write 3 things I'm grateful for", emoji: "🙏", kind: "build", time: "evening", tip: "Be specific: not 'family', but 'Maa's call this morning'." },
      { id: "journal", name: "Journal for 5 minutes", emoji: "📓", kind: "build", time: "evening", goal: { value: 5, unit: "min" }, tip: "Write how today felt. Your evening check-in counts." },
      { id: "nature", name: "Time outside", emoji: "🌳", kind: "build", time: "any", goal: { value: 15, unit: "min" }, tip: "A park, a terrace, a balcony. Leave your phone inside." },
      { id: "no-doomscroll", name: "No doomscrolling", emoji: "📱", kind: "quit", time: "any", tip: "Move social apps off your home screen. Friction works." },
    ],
  },
  {
    id: "sleep",
    title: "Sleep better",
    tagline: "Wake up ready, not tired",
    emoji: "😴",
    color: "sky",
    templates: [
      { id: "same-wake", name: "Wake up at the same time", emoji: "⏰", kind: "build", time: "morning", tip: "The most powerful sleep habit there is, weekends included." },
      { id: "no-screens-bed", name: "No screens 30 min before bed", emoji: "📵", kind: "quit", time: "evening", tip: "Charge your phone outside the bedroom." },
      { id: "no-late-caffeine", name: "No caffeine after 2 pm", emoji: "☕", kind: "quit", time: "afternoon", tip: "Caffeine stays in your body for hours after the last cup." },
      { id: "lights-out", name: "Lights out by 11 pm", emoji: "🌙", kind: "build", time: "evening", tip: "Set a 'start winding down' alarm at 10:30." },
      { id: "read-bed", name: "Read before bed", emoji: "📖", kind: "build", time: "evening", goal: { value: 10, unit: "pages" }, tip: "A paper book, not a screen, makes you sleepy faster." },
    ],
  },
  {
    id: "tidy",
    title: "Tidy life",
    tagline: "A calmer home, a clearer head",
    emoji: "🏠",
    color: "amber",
    templates: [
      { id: "dishes", name: "No dishes left overnight", emoji: "🍽️", kind: "build", time: "evening", tip: "Washing as you go makes it a 5-minute job." },
      { id: "tidy-10", name: "10-minute tidy", emoji: "🧹", kind: "build", time: "evening", goal: { value: 10, unit: "min" }, tip: "Set a timer. Stop when it rings, even if you're not done." },
      { id: "clothes-ready", name: "Lay out tomorrow's clothes", emoji: "👕", kind: "build", time: "evening", tip: "One less decision in the morning." },
      { id: "inbox", name: "Clear my inbox and messages", emoji: "📥", kind: "build", days: WEEKDAYS, time: "afternoon", tip: "Twice a day beats all day." },
      { id: "weekly-reset", name: "Weekly reset", emoji: "🔄", kind: "build", days: SUNDAY, time: "any", goal: { value: 30, unit: "min" }, tip: "Laundry, groceries, a look at next week's calendar." },
    ],
  },
  {
    id: "money",
    title: "Money habits",
    tagline: "Small daily choices that add up",
    emoji: "💰",
    color: "teal",
    templates: [
      { id: "log-spend", name: "Log what I spent today", emoji: "🧾", kind: "build", time: "evening", tip: "Use Money or just type 'spent 200 on lunch' in quick log." },
      { id: "no-spend", name: "No-spend day", emoji: "🛑", kind: "build", days: (1 << 2) | (1 << 4), time: "any", tip: "Two days a week with nothing but essentials. Bills don't count." },
      { id: "no-food-delivery", name: "No food delivery", emoji: "🛵", kind: "quit", time: "any", moneyPerDay: 250, tip: "Set your usual order's cost and watch the savings count up." },
      { id: "no-impulse", name: "Wait 24 hours before buying", emoji: "⏳", kind: "build", time: "any", tip: "Add it to your cart, close the app, decide tomorrow." },
      { id: "save-daily", name: "Put money aside", emoji: "🐷", kind: "build", time: "morning", goal: { value: 100, unit: "₹" }, tip: "Even ₹100 a day is ₹36,500 a year." },
    ],
  },
  {
    id: "quit",
    title: "Quit for good",
    tagline: "Break free and see what you get back",
    emoji: "🚭",
    color: "orange",
    templates: [
      { id: "no-smoking", name: "No smoking", emoji: "🚭", kind: "quit", time: "any", moneyPerDay: 200, tip: "Note when cravings hit. They pass in 3 to 5 minutes; a glass of water helps." },
      { id: "no-alcohol", name: "No alcohol", emoji: "🍺", kind: "quit", time: "evening", moneyPerDay: 300, tip: "Have a go-to alternative ready: soda with lime, kombucha, nimbu pani." },
      { id: "no-gutkha", name: "No tobacco or gutkha", emoji: "🚫", kind: "quit", time: "any", moneyPerDay: 50, tip: "Chew saunf or elaichi when the urge comes." },
      { id: "no-energy-drinks", name: "No energy drinks", emoji: "🥤", kind: "quit", time: "any", moneyPerDay: 120, tip: "Cold water and a 5-minute walk wake you up too." },
      { id: "no-phone-bed", name: "No phone in bed", emoji: "📵", kind: "quit", time: "evening", tip: "An alarm clock costs less than lost sleep." },
    ],
  },
  {
    id: "learn",
    title: "Learn and grow",
    tagline: "A little better than yesterday",
    emoji: "📚",
    color: "pink",
    templates: [
      { id: "read", name: "Read 10 pages", emoji: "📚", kind: "build", time: "evening", goal: { value: 10, unit: "pages" }, tip: "10 pages a day is about 12 books a year." },
      { id: "deep-work", name: "Deep work block", emoji: "🎯", kind: "build", days: WEEKDAYS, time: "morning", goal: { value: 50, unit: "min" }, tip: "Phone in another room. Start a Focus session to time it." },
      { id: "language", name: "Practise a language", emoji: "🗣️", kind: "build", time: "any", goal: { value: 15, unit: "min" }, tip: "Same time every day. Speaking out loud counts double." },
      { id: "revise", name: "Revise yesterday's notes", emoji: "🔁", kind: "build", time: "morning", goal: { value: 15, unit: "min" }, tip: "Reviewing within a day keeps most of what you learned." },
      { id: "call-family", name: "Call someone I care about", emoji: "📞", kind: "build", days: (1 << 3) | (1 << 0), time: "evening", tip: "Parents, grandparents, an old friend. Five minutes is enough." },
    ],
  },
];

export const ALL_TEMPLATES: (HabitTemplate & { color: HabitColor; category: string })[] = CATEGORIES.flatMap((c) =>
  c.templates.map((t) => ({ ...t, color: c.color, category: c.id })),
);

export const findTemplate = (id: string) => ALL_TEMPLATES.find((t) => t.id === id) ?? null;

export type ChallengePhase = {
  title: string;
  /** Days of the challenge, 1-based and inclusive. */
  from: number;
  to: number;
  /** What this phase is about and what to try. */
  tip: string;
  /** Templates that start on the phase's first day and run to the end. */
  add: string[];
};

export type HabitChallenge = {
  slug: string;
  title: string;
  tagline: string;
  emoji: string;
  color: HabitColor;
  days: number;
  /** Part of Pro when gating is on. */
  pro: boolean;
  outcomes: { emoji: string; label: string }[];
  phases: ChallengePhase[];
};

export const CHALLENGES: HabitChallenge[] = [
  {
    slug: "sleep-reset",
    title: "Sleep reset",
    tagline: "A calm bedtime routine in 30 days",
    emoji: "🌙",
    color: "sky",
    days: 30,
    pro: false,
    outcomes: [
      { emoji: "😌", label: "Fall asleep faster" },
      { emoji: "⚡", label: "More energy" },
      { emoji: "🧠", label: "Clearer mornings" },
      { emoji: "🗓️", label: "A steady rhythm" },
    ],
    phases: [
      { title: "Find your rhythm", from: 1, to: 7, tip: "Wake at the same time every day, even if you slept badly. Log your sleep in the evening check-in so you can see the change.", add: ["same-wake", "sunlight"] },
      { title: "Build the wind-down", from: 8, to: 21, tip: "Protect the last half hour of the day: no screens, no late caffeine, a few pages of a book instead.", add: ["no-screens-bed", "no-late-caffeine", "read-bed"] },
      { title: "Lock it in", from: 22, to: 30, tip: "Set a fixed lights-out time. By now the routine should start to feel automatic.", add: ["lights-out"] },
    ],
  },
  {
    slug: "walk-daily",
    title: "Walk every day",
    tagline: "From 15 minutes to 8,000 steps",
    emoji: "🚶",
    color: "green",
    days: 30,
    pro: false,
    outcomes: [
      { emoji: "❤️", label: "A stronger heart" },
      { emoji: "😊", label: "Better mood" },
      { emoji: "🔥", label: "Easy calories" },
      { emoji: "💡", label: "Fresh ideas" },
    ],
    phases: [
      { title: "Just get out", from: 1, to: 10, tip: "Any walk counts. After a meal is the easiest time to fit one in.", add: ["walk"] },
      { title: "Add steps", from: 11, to: 20, tip: "Aim for 8,000 steps. Walk while on calls and take the stairs.", add: ["steps"] },
      { title: "Make it yours", from: 21, to: 30, tip: "Add a stretch in the morning so your body loosens up for the day.", add: ["stretch"] },
    ],
  },
  {
    slug: "morning-energy",
    title: "Energising mornings",
    tagline: "Start every day on your own terms",
    emoji: "🌅",
    color: "amber",
    days: 21,
    pro: false,
    outcomes: [
      { emoji: "⚡", label: "More energy" },
      { emoji: "🎯", label: "Sharper focus" },
      { emoji: "😌", label: "Calmer starts" },
    ],
    phases: [
      { title: "First wins", from: 1, to: 7, tip: "Water before chai, then make your bed. Two easy wins before your phone.", add: ["water", "make-bed"] },
      { title: "Move and plan", from: 8, to: 14, tip: "Five minutes of stretching, then write today's top 3.", add: ["stretch", "plan-day"] },
      { title: "Light and calm", from: 15, to: 21, tip: "Step into daylight and sit quietly for five minutes.", add: ["sunlight", "meditate"] },
    ],
  },
  {
    slug: "calm-mind",
    title: "Calm mind",
    tagline: "Less stress in 21 days",
    emoji: "🪷",
    color: "violet",
    days: 21,
    pro: true,
    outcomes: [
      { emoji: "🌬️", label: "Breathe easier" },
      { emoji: "😴", label: "Sleep better" },
      { emoji: "🙂", label: "Kinder self-talk" },
    ],
    phases: [
      { title: "Notice", from: 1, to: 7, tip: "Box breathing whenever you feel tense, and three good things each night.", add: ["breathe", "gratitude"] },
      { title: "Practise", from: 8, to: 14, tip: "Add five minutes of meditation each morning.", add: ["meditate"] },
      { title: "Protect", from: 15, to: 21, tip: "Time outside and a break from the feed.", add: ["nature", "no-doomscroll"] },
    ],
  },
  {
    slug: "confidence",
    title: "Confidence booster",
    tagline: "Small brave steps, every day",
    emoji: "🌟",
    color: "pink",
    days: 30,
    pro: true,
    outcomes: [
      { emoji: "💪", label: "Self-belief" },
      { emoji: "🗣️", label: "Speak up" },
      { emoji: "🧭", label: "Know your wins" },
    ],
    phases: [
      { title: "See your wins", from: 1, to: 10, tip: "Each evening write three things you did well, however small. Your check-in has a wins box.", add: ["gratitude"] },
      { title: "Stand tall", from: 11, to: 20, tip: "Move your body every day. Confidence follows energy.", add: ["walk", "pushups"] },
      { title: "Grow", from: 21, to: 30, tip: "Learn something small each day. Skill builds confidence.", add: ["read"] },
    ],
  },
  {
    slug: "money-reset",
    title: "Money reset",
    tagline: "30 days to know where it all goes",
    emoji: "💰",
    color: "teal",
    days: 30,
    pro: true,
    outcomes: [
      { emoji: "🧾", label: "See every rupee" },
      { emoji: "🐷", label: "Save more" },
      { emoji: "😌", label: "Less money stress" },
    ],
    phases: [
      { title: "Track", from: 1, to: 10, tip: "Log every spend, every day. No judging yet, just notice.", add: ["log-spend"] },
      { title: "Cut", from: 11, to: 20, tip: "Two no-spend days a week, and a 24-hour pause before buying anything you want but don't need.", add: ["no-spend", "no-impulse"] },
      { title: "Save", from: 21, to: 30, tip: "Move a little into savings each morning. Set up a savings goal in Money to give it a home.", add: ["save-daily"] },
    ],
  },
  {
    slug: "exam-sprint",
    title: "Exam focus sprint",
    tagline: "30 days of steady, calm study",
    emoji: "🎯",
    color: "blue",
    days: 30,
    pro: true,
    outcomes: [
      { emoji: "📚", label: "Cover more" },
      { emoji: "🧠", label: "Remember more" },
      { emoji: "😴", label: "Rested, not burnt out" },
    ],
    phases: [
      { title: "Show up", from: 1, to: 10, tip: "One deep work block a day, phone in another room. Use Study or Focus to time it.", add: ["deep-work"] },
      { title: "Remember", from: 11, to: 20, tip: "Start each day by revising yesterday's notes. It locks in what you learned.", add: ["revise"] },
      { title: "Recover", from: 21, to: 30, tip: "Sleep is when memory sets. Lights out on time, and a walk to clear your head.", add: ["lights-out", "walk"] },
    ],
  },
  {
    slug: "digital-detox",
    title: "Digital detox",
    tagline: "Take back your time from your phone",
    emoji: "📵",
    color: "orange",
    days: 21,
    pro: true,
    outcomes: [
      { emoji: "⏳", label: "Hours back" },
      { emoji: "🎯", label: "Better focus" },
      { emoji: "😴", label: "Deeper sleep" },
    ],
    phases: [
      { title: "Bedroom first", from: 1, to: 7, tip: "No phone in bed. Charge it outside the room.", add: ["no-phone-bed"] },
      { title: "Less feed", from: 8, to: 14, tip: "No doomscrolling. Move social apps off your home screen.", add: ["no-doomscroll"] },
      { title: "Fill the space", from: 15, to: 21, tip: "Use the time you got back: read, go outside.", add: ["read", "nature"] },
    ],
  },
];

export const findChallenge = (slug: string) => CHALLENGES.find((c) => c.slug === slug) ?? null;

/** Each habit a challenge adds, with the day it starts on (1-based). */
export function challengeHabits(c: HabitChallenge): { template: HabitTemplate & { color: HabitColor; category: string }; startDay: number }[] {
  const seen = new Set<string>();
  const out: { template: HabitTemplate & { color: HabitColor; category: string }; startDay: number }[] = [];
  for (const p of c.phases)
    for (const id of p.add) {
      const t = findTemplate(id);
      if (!t || seen.has(id)) continue;
      seen.add(id);
      out.push({ template: t, startDay: p.from });
    }
  return out;
}
