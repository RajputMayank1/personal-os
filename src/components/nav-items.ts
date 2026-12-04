import { Inbox, Gift, BookOpen, Compass, Link2, BrainCircuit, FolderKanban, Hourglass, StickyNote, Share2, House, FileText, Package, Plane, Clapperboard, GraduationCap, Target, Timer, CalendarClock, CalendarDays, HeartPulse, LineChart, ListChecks, Repeat, Settings, Sparkles, Sun, UtensilsCrossed, Wallet } from "lucide-react";

export type NavItem = { href: string; label: string; icon: typeof Sun; blurb: string };

/** Every area of the app. The phone's bottom bar picks four of them (see app-nav.tsx). */
export const NAV: NavItem[] = [
  { href: "/", label: "Today", icon: Sun, blurb: "Your day at a glance" },
  { href: "/tasks", label: "Tasks", icon: Inbox, blurb: "Inbox, due today, upcoming and repeating tasks" },
  { href: "/health", label: "Health", icon: HeartPulse, blurb: "Water, steps, sleep, weight, workouts" },
  { href: "/money", label: "Money", icon: Wallet, blurb: "Spending, budgets, subscriptions, savings, debt, net worth" },
  { href: "/insights", label: "Insights", icon: LineChart, blurb: "Trends and patterns" },
  { href: "/coach", label: "Coach", icon: Compass, blurb: "Life score, weekly plan and what's linked in your data" },
  { href: "/report", label: "Monthly report", icon: FileText, blurb: "Your month across every area" },
  { href: "/share", label: "Share progress", icon: Share2, blurb: "A card of your month for social media" },
  { href: "/wrapped", label: "Year Wrapped", icon: Gift, blurb: "Your year as a story of shareable cards" },
  { href: "/habits", label: "Habits", icon: Repeat, blurb: "Build or quit habits" },
  { href: "/food", label: "Food", icon: UtensilsCrossed, blurb: "Meals, caffeine, alcohol, fasting, groceries" },
  { href: "/study", label: "Study", icon: BrainCircuit, blurb: "Exam syllabus progress and extreme study sessions" },
  { href: "/notes", label: "Notes", icon: StickyNote, blurb: "Quick notes, lists and ideas" },
  { href: "/projects", label: "Projects", icon: FolderKanban, blurb: "Projects, sub-projects, tasks and subtasks" },
  { href: "/timelog", label: "Time log", icon: Hourglass, blurb: "Meditation, reading, practice and streaks" },
  { href: "/focus", label: "Focus", icon: Timer, blurb: "Timers, focus sessions, deep work" },
  { href: "/goals", label: "Goals", icon: Target, blurb: "Goals and key results (OKRs)" },
  { href: "/learn", label: "Learn", icon: GraduationCap, blurb: "Books, courses and skills" },
  { href: "/media", label: "Watchlist", icon: Clapperboard, blurb: "Movies, shows, games, podcasts" },
  { href: "/travel", label: "Travel", icon: Plane, blurb: "Trips, packing, trip spending, places" },
  { href: "/stuff", label: "Things", icon: Package, blurb: "Collections, value, cost per use" },
  { href: "/trackers", label: "Trackers", icon: ListChecks, blurb: "Your own daily trackers" },
  { href: "/journal", label: "Journal", icon: BookOpen, blurb: "Wins, gratitude, reflections" },
  { href: "/history", label: "History", icon: CalendarDays, blurb: "Any past day" },
  { href: "/family", label: "Family", icon: House, blurb: "Shared grocery list and to-dos with your household" },
  { href: "/life", label: "Life", icon: CalendarClock, blurb: "Renewals, documents and people" },
  { href: "/connections", label: "Connected apps", icon: Link2, blurb: "Strava and Fitbit, synced automatically" },
  { href: "/pro", label: "Pro", icon: Sparkles, blurb: "AI, patterns, experiments, reports and more" },
  { href: "/settings", label: "Settings", icon: Settings, blurb: "Profile, reminders, export" },
];

/** On phones these get an icon at the top right; everything else is under More. */
export const MOBILE_TOP = ["/habits", "/journal"];
