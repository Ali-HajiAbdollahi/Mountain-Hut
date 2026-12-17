TEMPLATE FOR RETROSPECTIVE (Team 05)
====================================

## PROCESS MEASURES

### Macro statistics

- Number of stories committed vs done : 4 vs 4
- Total points committed vs done : 22 vs 22
- Nr of hours planned vs spent (as a team) : 100h 40m vs 99h 55m

### Detailed statistics

| Story                                            | # Tasks      | Points       | Hours est.         | Hours actual      |
| ------------------------------------------------ | ------------ | ------------ | ------------------ | ----------------- |
| _#0_                                             | 8            | -            | 20h 00m            | 18h 25m           |
| MH-13 Modify reservations as staff               | 13           | 8            | 25h 00m            | 25h 10m           |
| MH-14 Receive updates on modified reservations   | 11           | 3            | 15h 30m            | 15h 50m           |
| MH-25 Access emergency details of overdue hikes | 13           | 8            | 18h 55m            | 19h 10m           |
| MH-15 Manage and cancel reservations as warden   | 14           | 3            | 21h 15m            | 21h 20m           |
| **Total**                                  | **59** | **22** | **100h 40m** | **99h 55m** |

- Hours per task <span style="color:red">per person</span> (average, standard deviation)

  * 1.26h average, 0.79h standard deviation (hours spent)
  * A task with several assignees is counted once per assignee, with its hours divided by the number of assignees
- Total task estimation error ratio: sum of total hours estimation / sum of total hours spent -1 = 100h 40m / 99h 55m − 1 = **+0.008**

## QUALITY MEASURES

- Unit Testing:

  - Total hours estimated: 3h 05m
  - Total hours spent: 3h 00m
  - Nr of automated unit test cases: 731 in total (backend 523, frontend 208), of which 125 added in this sprint (backend 91, frontend 34)
  - Coverage:

    - Backend: 97.6% unit + integration
    - Frontend: 94.3% unit + integration
- Integration testing:

  - Total hours estimated: 4h 00m
  - Total hours spent: 4h 25m
- E2E testing:

  - Total hours estimated: 3h 25m
  - Total hours spent: 3h 25m
- Code review:

  - Total hours estimated: 2h 00m
  - Total hours spent: 0h 55m
- Technical Debt management:

  - Strategy adopted (summary): we analyze the code with SonarCloud on every push and PR, and a story is done only if its PR passes the quality gate on new code and introduces no new High severity issue. High severity and application-code issues are fixed first, low-effort issues next, while low-interest issues are explicitly accepted with a justification. TD work is planned as sprint tasks on YouTrack. The full strategy we adopted is described in `TD_strategy.md` on the main branch. In this sprint we fixed the Docker-related issues that we had postponed in the previous sprint.
  - Total hours estimated at sprint planning: 1h 30m (evaluation of the initial TD)
  - Total hours spent: 1h 30m

## ASSESSMENT

**What caused your errors in estimation (if any)?**

The largest deviation was in the general tasks, where code review took 55m instead of 2h and the README update 30m instead of 1h, so overall we slightly overestimated. Some work was added to YouTrack as new tasks during the sprint (for example "fix previous stories" and the "Overdue" status shown to the hiker). As in the previous sprint, story points still did not match the real effort: MH-15 (3 points) took 21h 20m, more than MH-25 (8 points, 19h 10m).

**What lessons did you learn (both positive and negative) in this sprint?**

On the positive side, splitting the work into small, well-defined tasks finally paid off: estimates held, everyone knew who was working on what, and team members blocked each other less often. On the negative side, we learned that the requirements must be reread carefully at every planning, not only at the beginning of the project. We also observed that when most of the work is delivered in the last days of the sprint, code review, E2E tests and fixes all end up being done under time pressure.

**Which improvement goals set in the previous retrospective were you able to achieve?**

Pull Requests were reviewed and merged much faster than in the previous sprint, so nobody remained blocked for long. Logging time on shared tasks was only partially achieved since review time was not always logged right away.

**Which ones you were not able to achieve? Why?**

Reviews became faster but remained informal: often a teammate took a quick look and the PR was merged, without an assigned reviewer or an explicit approval on GitHub, so the second part of the goal was not met. During the end-of-sprint rush, unblocking each other felt more important than following the process. This is also visible in the time spent: code review took 55m against the 2h planned.

**Improvement goals for the next sprint and how to achieve them (technical tasks, team coordination, etc.)**

Since this was the last sprint, these are the practices we will carry into future projects:

1. Recheck the requirements at every planning against the client's specifications and clarifications.
2. Integrate early: open a first Pull Request halfway through the sprint instead of delivering everything at the end.
3. Make review part of the work, with an assigned reviewer and an explicit approval, even when time is short.

**One thing you are proud of as a Team!!**

We started from an app that only showed the hut's information and ended with a complete product: hikers book meals and register their hikes, staff manage reservations, and the warden can step in when a group is late. We also improved the look of the application: its colors now recall nature, which suits a mountain hut better. What we are proudest of is how we grew as a team: we learned to estimate, to divide the work and to help each other when someone was stuck.
