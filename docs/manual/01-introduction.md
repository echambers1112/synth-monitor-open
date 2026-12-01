# 1. What it is and what you get

## The problem

Infrastructure monitoring can show that every server, process and port in an application
is healthy while users still cannot log in. The login form may have changed, a dependency
may be timing out, a certificate may have lapsed, or a page may load without the one panel
people came for. Each component looks fine; the experience is broken.

**Synthetic monitoring** closes that gap by doing what a user does, on a schedule:
open the site, sign in, click through a task, and check the result. If any of that fails
or slows down, you hear about it before your users do, and you can see exactly which step
went wrong.

## What the Synthetic Monitor does

- It **runs scripted browser journeys** against your applications. The scripts are
  [Playwright](05-playwright-and-writing-tests.md) tests running a real Chromium browser,
  so pages behave as they do for people: JavaScript, redirects, single sign-on pages, the
  lot.
- It **measures each step separately.** A journey is broken into named steps ("Log in",
  "Open the report", "Check the total"), and each step has its own duration and pass/fail
  result. A slow login and a broken report are different problems, so they appear as
  different metrics.
- It **keeps the evidence.** Every failure keeps a screenshot taken at the moment it
  failed, the error text, and (for signed-in Operators) a Playwright trace you can replay
  step by step.
- It **names the likely cause.** A failed run is marked with where it most likely broke:
  the name lookup, the connection, the certificate, an HTTP status, a script on the page,
  an element that never appeared, a check, or the time limit. The failure page shows the
  evidence for each layer, readable without opening the trace.
- It **reports to Skylar One.** SL1 polls the monitor every five minutes, records every
  step as a metric, raises a Major event after two consecutive failures, and clears it
  automatically on the next pass. The event text names the test and step, and links
  straight to the failing run. The whole-run row's event text also names the likely
  cause and the host it concerns.
- It **watches itself.** If the monitor stops running a test on schedule, or cannot
  retrieve a test's credentials, SL1 hears about that separately. "The monitor is broken"
  is not reported as "your application is broken", and a silent monitor is not mistaken
  for a healthy application.

## What you get

There are two deliverables. You install both.

### The monitor (a container)

One container image runs everything on the monitoring side:

- **the scheduler**, which runs each test on its own cron schedule;
- **the browser runner**: Playwright and Chromium, headless;
- **the results store**: SQLite, on a mounted volume;
- **a web UI** for people: an overview, the test inventory, failures with screenshots,
  an activity log, and deployment status;
- **an HTTP API** for SL1 and for scripts.

A second, small **nginx** container sits in front of it and terminates HTTPS on port 443.
Three **starter tests** ship ready to point at your own Skylar One (see
[Chapter 3](03-installing-the-monitor.md#the-starter-tests)), so you have working
monitors before writing anything.

### The Synthetic Monitor PowerPack (for Skylar One)

One importable file carries the whole SL1 side:

| Content | What it does |
|---|---|
| **Synth Monitor: Steps** Dynamic Application | Collects every step's duration, status, consecutive-failure count and event text, once per test group |
| **Synth Monitor: Monitor Health** Dynamic Application | Collects whether each test is running to schedule and can reach its credentials |
| **Eight event policies** | Raise Major on two consecutive step failures and on tester faults, Minor on a slow step, and clear each automatically. Every policy carries a write-up: what it means, likely causes, what to check first |
| **Synthetic Monitoring dashboard** | Service health, active synthetic events, the monitored checks, and step-duration trends |
| **Business Service template** | A ready-made service tree: Business Service → IT Service → one Device Service per check, plus the tester |
| **Example credential** | A Basic/Snippet credential template to point at your monitor |

The PowerPack also carries the execution environment its Dynamic Applications run in, so
nothing else needs installing on SL1.

```mermaid
flowchart LR
  subgraph yours["Your network"]
    subgraph monitor["Synthetic Monitor host"]
      N[nginx :443] --> M[monitor container<br/>scheduler · Playwright · API · UI]
      M --> V[(data volume<br/>results · screenshots · traces)]
    end
    M -- "real browser sessions" --> A1[Application A]
    M -- "real browser sessions" --> A2[Application B]
  end
  subgraph sl1["Skylar One"]
    C[Data Collector] -- "HTTPS poll, every 5 min" --> N
    P[Synthetic Monitor PowerPack<br/>DAs · events · dashboard · services]
  end
  U[People] -- "web UI" --> N
  U -- "events, dashboard, services" --> sl1
```

## Vocabulary

| Term | Meaning |
|---|---|
| **Test** | One monitored journey, for example "Log in and open the sales report". It is defined by a Playwright spec file plus a schedule, groups and the credentials it may use |
| **Step** | One named part of a test (`test.step()` in the spec). Each step becomes its own metric in SL1 |
| **Run** | One execution of a test. A run passes only if every step passes |
| **Group** | A label on a test that decides which SL1 device collects it. One group maps to one SL1 virtual device |
| **Whole-run row** | An extra per-test metric that catches failures outside any named step, such as a crash before the first step |
| **Consecutive failures** | How many runs in a row a test has not passed. Events raise at 2 |
| **Target** | The application a test exercises |
| **Tester** | The monitor itself. "Tester health" asks whether the monitor could run the test at all |
| **Virtual device** | An SL1 device that represents something without an IP of its own. Here, one per test group, plus one for the tester |
| **Device Service / IT Service / Business Service** | SL1's three service levels. Device Services contain devices, and IT and Business Services roll up the services below them |

## What it is not

- **Not a load tester.** One browser runs one test at a time. The goal is a faithful,
  repeatable user journey, not traffic volume.
- **Not real-user monitoring.** It does not watch your actual users. It *is* a user, a
  scripted one, which is exactly why it notices problems when nobody is using the site.
- **Not a replacement for infrastructure monitoring.** It tells you the experience is
  broken and where in the journey. Your existing SL1 monitoring tells you which component
  is at fault. The service map puts the two side by side.
