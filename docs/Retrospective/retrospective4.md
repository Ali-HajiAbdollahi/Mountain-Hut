TEMPLATE FOR RETROSPECTIVE (Team 05)
====================================

## PROCESS MEASURES

### Macro statistics

- Number of stories committed vs done : 4 vs 4
- Total points committed vs done : [X] vs [X]
- Nr of hours planned vs spent (as a team) : 100h 40m vs 101h 25m

### Detailed statistics

| Story                                              | # Tasks      | Points       | Hours est.        | Hours actual      |
| -------------------------------------------------- | ------------ | ------------ | ----------------- | ----------------- |
| _#0_                                               | 8            | -            | 20h 00m           | 19h 55m           |
| MH-13 Modify reservations as staff               | 14           | [X]          | 26h 30m           | 26h 50m           |
| MH-14 Receive updates on modified reservations   | 10           | [X]          | 14h 45m           | 15h 00m           |
| MH-74 Access emergency details of overdue hikes  | 13           | [X]          | 18h 55m           | 19h 10m           |
| MH-15 Manage and cancel reservations as warden   | 14           | [X]          | 20h 30m           | 20h 30m           |
| **Total**                                          | **59**       | **[X]**      | **100h 40m**      | **101h 25m**      |

- Hours per task <span style="color:red">per person</span> (average, standard deviation)
  * [X]h average, [X]h standard deviation (hours spent)
  * A task with several assignees is counted once per assignee, with its hours divided by the number of assignees
- Total task estimation error ratio: sum of total hours estimation / sum of total hours spent -1 = 100h 40m / 101h 25m − 1 = **−0.007**

## QUALITY MEASURES

- Unit Testing:

  - Total hours estimated: 3h 05m
  - Total hours spent: 3h 00m
  - Nr of automated unit test cases: [X] in total (backend [X], frontend [X]), of which [X] added in this sprint (backend [X], frontend [X])
  - Coverage (lines):

    - Backend: [X]% unit + integration
    - Frontend: [X]% unit + integration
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

  - Strategy adopted (summary): we analyze the code with SonarCloud on every push and PR, and a story is done only if its PR passes the quality gate on new code and introduces no new High severity issue. High severity and application-code issues are fixed first, low-effort issues next, while low-interest issues are explicitly accepted with a justification. TD work is planned as sprint tasks on YouTrack and every decision is recorded in `TD_strategy.md` on the main branch.
  - Total hours estimated at sprint planning: 1h 30m (evaluation of the initial TD)
  - Total hours spent: 1h 30m

## ASSESSMENT

**What caused your errors in estimation (if any)?**

Our estimates were accurate: after four sprints we know how long our usual tasks take, and we planned 100h 40m against 101h 25m spent across 59 tasks. The deviation came from the work we had not foreseen rather than from the tasks we had planned. Late in the sprint we found that the registration flow did not collect the hiker's emergency contact, which the warden's emergency screen requires. In addition, some fixes to earlier stories and a restyling of the app emerged during the sprint. None of this was part of the estimate, because it had not been identified during planning.

**What lessons did you learn (both positive and negative) in this sprint?**

On the positive side, splitting the work into small, well-defined tasks finally paid off: estimates held, everyone knew who was working on what, and team members blocked each other less often. On the negative side, we learned that the requirements must be reread carefully at every planning, not only at the beginning of the project. We also observed that when most of the work is delivered in the last days of the sprint, code review, E2E tests and fixes all end up being done under time pressure.

**Which improvement goals set in the previous retrospective were you able to achieve?**

Pull Requests were reviewed and merged much faster than in the previous sprint, so nobody remained blocked for long. The time spent in meetings was also logged immediately after each meeting.

**Which ones you were not able to achieve? Why?**

Reviews became faster but remained informal: often a teammate took a quick look and the PR was merged, without an assigned reviewer or an explicit approval on GitHub. During the end-of-sprint rush, unblocking each other felt more important than following the process. Review time was also not always logged right away.

**Improvement goals for the next sprint and how to achieve them (technical tasks, team coordination, etc.)**

Since this was the last sprint, these are the practices we will carry into future projects:

1. Recheck the requirements at every planning against the client's specifications and clarifications.
2. Integrate early: open a first Pull Request halfway through the sprint instead of delivering everything at the end.
3. Write tests together with the code, so that one person does not become a bottleneck.
4. Make review part of the work, with an assigned reviewer and an explicit approval, even when time is short.

**One thing you are proud of as a Team!!**

We started from an app that only showed the hut's information and ended with a complete product: hikers book meals and register their hikes, staff manage reservations, and the warden can step in when a group is late. What we are proudest of is how we grew as a team: we learned to estimate, to divide the work and to help each other when someone was stuck.