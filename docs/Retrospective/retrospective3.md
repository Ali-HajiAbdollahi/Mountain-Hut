TEMPLATE FOR RETROSPECTIVE (Team 05)
====================================

## PROCESS MEASURES

### Macro statistics

- Number of stories committed vs done : 4 vs 4
- Total points committed vs done : 20 vs 20
- Nr of hours planned vs spent (as a team) : 97h 30m vs 98h 45m

### Detailed statistics

| Story                         | # Tasks      | Points       | Hours est.        | Hours actual      |
| ----------------------------- | ------------ | ------------ | ----------------- | ----------------- |
| _#0_                          | 13           | -            | 28h 10m           | 28h 15m           |
| MH-12 Monitor occupancy       | 9            | 5            | 11h 40m           | 11h 35m           |
| MH-22 Confirm safe arrival    | 12           | 5            | 10h 25m           | 10h 35m           |
| MH-23 Register party members  | 12           | 5            | 16h 15m           | 16h 20m           |
| MH-24 Identify overdue hikers | 19           | 5            | 31h 00m           | 32h 00m           |
| **Total**               | **65** | **20** | **97h 30m** | **98h 45m** |

- Hours per task  <span style="color:red">per person</span>  (average, standard deviation)
  * 1.15h average, 0.68h standard deviation (hours spent)
  * A task with several assignees is counted once per assignee, with its hours divided by the number of assignees
- Total task estimation error ratio: sum of total hours estimation / sum of total hours spent -1 = 97h 30m / 98h 45m − 1 = **−0.013**

## QUALITY MEASURES

- Unit Testing:

  - Total hours estimated: 2h 20m
  - Total hours spent: 3h 10m
  - Nr of automated unit test cases: 606 in total (backend 432, frontend 174), of which 287 added in this sprint (backend 241, frontend 46)
  - Coverage (lines):

    - Backend: 97.1% unit + integration
    - Frontend: 90.0% unit + integration
- Integration testing:

  - Total hours estimated: 3h 00m
  - Total hours spent: 3h 45m
- E2E testing:

  - Total hours estimated: 4h 00m
  - Total hours spent: 3h 10m
- Code review:

  - Total hours estimated: 2h 00m
  - Total hours spent: 2h 00m
- Technical Debt management:

  - Strategy adopted (summary): we analyze the code with SonarCloud on every push and PR, and a story is done only if its PR passes the quality gate on new code and introduces no new High severity issue. High severity and application-code issues are fixed first, low-effort issues next, while low-interest issues are explicitly accepted with a justification. TD work is planned as sprint tasks on YouTrack and every decision is recorded in `TD_strategy.md` on the main branch.
  - Total hours estimated at sprint planning: 7h 30m (SonarCloud setup 1h 30m, TD strategy 1h, fixing TD issues 4h, unit tests for authService 1h)
  - Total hours spent: 7h 40m

## ASSESSMENT

**What caused your errors in estimation (if any)?**

Our overall estimate was again very close to the actual effort: we planned 97h 30m and spent 98h 45m across 65 tasks. The largest deviation was in MH-24, which took 1h longer than planned. Almost all of it came from testing: unit and integration tests took 30m more each, while E2E tests took 20m less. The other stories stayed within 10m of their estimate. We also noticed that all four stories were worth 5 points, but their actual effort ranged from 10h 35m (MH-22) to 32h (MH-24), so our story points did not reflect the real complexity of the stories.

**What lessons did you learn (both positive and negative) in this sprint?**

On the positive side, introducing technical debt management with SonarCloud made code quality visible and measurable: we now have a shared baseline and a clear rule to decide which issues to fix and which to accept. Sharing the code review among the whole team, instead of leaving it to one person at the end of the sprint, made it lighter and gave more time to fix the problems found. On the negative side, we learned that time on shared tasks such as Scrum meetings is easy to forget: at the end of the sprint some team members had not logged it yet and someone else had to do it. The same happened with code review, which was not always logged in the time spent.

**Which improvement goals set in the previous retrospective were you able to achieve?**

We scheduled the Scrum meetings during sprint planning, and both planned meetings took place. We also started estimating testing tasks based on the size of each story instead of using a flat value: for example, the largest story (MH-24) received higher estimates for unit and integration tests than the smaller ones.

**Which ones you were not able to achieve? Why?**

We only partially achieved the goal of logging spent time at the end of every work session. Individual tasks were updated regularly, but the time for shared tasks, such as the Scrum meetings, had not been logged by every participant by the end of the sprint, because nobody was responsible for checking it.

**Improvement goals for the next sprint and how to achieve them (technical tasks, team coordination, etc.)**

1. Log time on shared tasks immediately: at the end of each Scrum meeting, every participant logs their time before leaving, every reviewer logs the time of a code review as soon as the review is completed, and the Scrum Master checks that all entries are present.
2. Review and merge Pull Requests faster: during this sprint some Pull Requests waited a long time before being accepted, and the team members whose work depended on them were blocked. Every Pull Request will have a reviewer assigned when it is opened and announced in the team chat, the reviewer will review it within 24 hours.

**One thing you are proud of as a Team!!**

We set up SonarCloud and a technical debt strategy for the first time. At first SonarCloud's automatic analysis could not analyze our Flutter client, because it does not support Dart: we solved the problem by running the analysis from GitHub Actions, so now the client is analyzed and its coverage is measured like the backend.
