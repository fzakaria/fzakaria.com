---
layout: post
title: 'QEMU is wasting your time'
date: 2026-12-12 10:00 -0800
excerpt_separator: <!--more-->
---

[NixOS tests](https://nixos.org/manual/nixos/stable/#sec-nixos-tests) are one of the best parts of [nixpkgs](https://github.com/NixOS/nixpkgs) and heavily underutilized. You can define tests based on a set of declarative NixOS configurations and use a Python shell to interact with them through QEMU as the backend. It's like Docker Compose but good.

<!--more-->

The biggest hurdle with any orchestration tool is dealing with time. Services take time to start, timers take time to fire, caches take time to expire.
These are all often done in a pull-based manner: you start something and then wait for it to reach the desired state.

For NixOS tests running in QEMU, that pull-based waiting becomes painfully real.

Of the 1,662 files under `nixos/tests`, 1,424 wait on something.

```plotnine
import pandas as pd
from plotnine import *

# Call sites in nixos/tests of nixpkgs, counted with grep over the tree at
# KiaraGrouwstra/nixpkgs@f766cc24a5d8: every `.wait_for_*(` and
# `.wait_until_*(`, and every `.sleep(N)` with a literal N.
df = pd.DataFrame({
    "call": ["wait_for_unit", "wait_until_succeeds", "wait_for_open_port",
             "other wait_*", "sleep(N)", "wait_for_file", "wait_for_text"],
    "sites": [2614, 1360, 1008, 576, 347, 278, 201],
})
df["call"] = pd.Categorical(df.call, categories=df.sort_values("sites").call.tolist())

plot = (
    ggplot(df, aes("call", "sites"))
    + geom_col(fill="#b1201d", width=0.7)
    + geom_text(aes(label="sites"), format_string="{:,}", ha="left", nudge_y=40, size=8)
    + coord_flip()
    + scale_y_continuous(limits=(0, 2950))
    + labs(x="", y="call sites")
)
plot.width, plot.height = 7.0, 2.8
```
{: title="How NixOS tests wait, by number of call sites. wait_for_unit 2,614, wait_until_succeeds 1,360, wait_for_open_port 1,008, other wait functions 576, a literal sleep 347, wait_for_file 278 and wait_for_text 201."}

Can we fast-forward time? What if the clock just skipped ahead?

[Rewind](https://rewindvm.dev) is a deterministic VM, and a deterministic VM controls its own clock.

> **Aside**
> This post is inspired by a discussion with [Kiara](https://github.com/KiaraGrouwstra), who has landed 18 pull requests in Rewind over the last month, nearly all of them with one goal: run NixOS tests in it. If you want to follow her work, check out her [branch on nixpkgs](https://github.com/NixOS/nixpkgs/compare/master...KiaraGrouwstra:nixpkgs:rewindvm-driver-vm).
>
> The run is deterministic, so a flaky test fails every time, and you can replay and debug it afterwards.
{: .alert .alert-note }

How obscene is the waiting in NixOS tests?

Here is the whole [`atd` test](https://github.com/NixOS/nixpkgs/blob/bd84275f6064881cce9c531b3326fb36db573072/nixos/tests/atd.nix). The `at` command has a resolution of one minute, so the test schedules two jobs and then waits for them:

```python
machine.wait_for_unit("atd.service")

machine.succeed("echo 'touch ~root/at-1' | at now+1min")
machine.succeed("su - alice -c \"echo 'touch at-1' | at now+1min\"")

machine.succeed("sleep 1.5m")

machine.succeed("test -f ~root/at-1")
machine.succeed("test -f ~alice/at-1")
```
{: data-mark="6"}

There is no way to get around the sleep in QEMU; it will always cost you real time.

[![Roll Safe meme: a man taps his temple, "Can't waste 90 seconds on sleep 1.5m if the VM owns the clock"](/assets/images/rewind_nixos_rollsafe_meme.png)](/assets/images/rewind_nixos_rollsafe_meme.png)
{: style="--image-width: 22rem"}

Time inside Rewind is _virtual_. To replay a run exactly, the guest can never see the host's clock, because the host's clock is different every time.

Rewind's clock moves as the guest does work. When the guest goes idle, nothing forces it to tick in real time, so it jumps straight to the next timer.

<figure>
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 170" role="img" class="zz"
     style="display:block;margin-inline:auto;max-width:40rem;width:100%;height:auto"
     aria-label="Two timelines of the atd test on the same wall-clock axis. In QEMU the test boots for 9 seconds, then sleeps for 90, then checks its files, ending at 102 seconds. In Rewind the same test packs its image for 3 seconds, then boots, sleeps 90 virtual seconds and checks its files in the remaining 2, ending at 5 seconds.">
<style>
  .zz { font-family: var(--mono, ui-monospace, monospace); }
  .zz-t { font-size: 12px; fill: var(--ink, #1a1815); }
  .zz-s { font-size: 10.5px; fill: var(--ink-muted, #565046); }
  .zz-work { fill: var(--ink-faint, #6f685b); }
  .zz-sleep { fill: var(--paper-raised, #ebe6da); stroke: var(--rule-strong, #c2b9a6); stroke-dasharray: 4 3; }
  .zz-fast { fill: var(--accent, #9e3413); }
  .zz-accent { fill: var(--accent, #9e3413); font-weight: bold; }
  .zz-axis { stroke: var(--ink-faint, #6f685b); stroke-width: 1; }
</style>
<!-- 5 px a second, from x = 90. -->
<text x="10" y="42" class="zz-t">QEMU</text>
<rect x="90" y="26" width="47" height="26" rx="3" class="zz-work"/>
<rect x="137" y="26" width="450" height="26" rx="3" class="zz-sleep"/>
<rect x="587" y="26" width="13" height="26" rx="3" class="zz-work"/>
<text x="362" y="43" class="zz-s" text-anchor="middle">sleep 1.5m 💤</text>
<text x="606" y="43" class="zz-s">102 s</text>

<text x="10" y="92" class="zz-t">Rewind</text>
<rect x="90" y="76" width="14" height="26" rx="3" class="zz-work"/>
<rect x="104" y="76" width="11" height="26" rx="3" class="zz-fast"/>
<text x="123" y="93" class="zz-accent" font-size="12">5 s</text>
<text x="90" y="118" class="zz-s">pack the image, 3 s</text>
<text x="104" y="132" class="zz-s zz-accent">boot + 91 virtual seconds, 2 s</text>

<line x1="90" y1="148" x2="600" y2="148" class="zz-axis"/>
<text x="90" y="163" class="zz-s" text-anchor="middle">0</text>
<text x="340" y="163" class="zz-s" text-anchor="middle">50 s</text>
<text x="600" y="163" class="zz-s" text-anchor="end">100 s of your time</text>
</svg>
</figure>

```console
[1.09s] machine: must succeed: sleep 1.5m
[91.09s] machine: (finished: must succeed: sleep 1.5m, in 90.00 seconds)
...
[91.09s] test script finished in 91.09s
rewind: run 6646462fdf2fe681 exited:0 after 37871 steps, 91.143s virtual, 2.057s wall (poweroff)
```
{: data-mark="5"}

The guest still experiences the full passage of time. You just don't have to wait for it in real time.

> **Can't QEMU do this?**
> Only without KVM. QEMU can skip an idle guest ahead with `-icount sleep=off`, but that flag needs QEMU to emulate every instruction itself, which is far slower than the sleep would be.
{: .alert .alert-note }

Nearly all NixOS tests can be run in Rewind, making it a broadly applicable tool for speeding up test execution.[^count]

[^count]: Kiara evaluated that 1,162 of the 1,247 tests in `nixosTests` can run in Rewind. Those that are failing are broken for unrelated reasons.

A small sample of tests shows how much faster Rewind can be compared to QEMU for building and running NixOS tests.

```plotnine
import pandas as pd
from plotnine import *

# One row per test and mode, the median of 3 builds. See the header of the
# CSV for how it was run.
df = pd.read_csv("_data/nixos-tests-qemu-vs-rewind.csv", comment="#")
wide = df.pivot(index="test", columns="mode", values="wall_seconds").reset_index()
order = wide.sort_values("qemu").test.tolist()
df["test"] = pd.Categorical(df.test, categories=order)
wide["test"] = pd.Categorical(wide.test, categories=order)
df["machine"] = df["mode"].map({"qemu": "QEMU", "rewind": "Rewind"})

plot = (
    ggplot(df, aes("test", "wall_seconds"))
    + geom_segment(wide, aes(x="test", xend="test", y="rewind", yend="qemu"),
                   color="#8a8170", size=0.8)
    + geom_point(aes(color="machine"), size=2.6)
    + coord_flip()
    + scale_color_manual(values={"QEMU": "#b1201d", "Rewind": "#2f6f73"})
    + labs(x="", y="seconds to build the test", color="")
)
plot.width, plot.height = 7.0, 5.2
```
{: title="Median wall-clock seconds to build each of 21 NixOS tests in QEMU and in Rewind. Every test is faster in Rewind. atd drops from 102 seconds to 5, openssh from 92 to 33, unbound from 47 to 11 and samba from 34 to 7. uptime-kuma gains the least, from 17 to 14."}

## Speed is the byproduct

The speed is a side effect. Being fast was never a goal.

Rewind set out to make it easy to reproduce and understand failures. That was only the beginning of the rabbit hole.

It was pretty evident that once you have a way to perfectly reproduce an execution, you can start to analyze it beyond just whether it passes or fails. `rewind time` reads the recording and tells you [where the test's time went]({% post_url 2026-11-12-worshipping-at-the-altar-of-brendan-gregg %}):

```console
$ rewind time 069ea579
nixos-test-atd
    92.2 s  elapsed on the VM's one CPU
    91.8 s  critical path: the least it can take on any number of CPUs
            98% asleep (clock_nanosleep 90.0 s), 2% computing

The critical path by process
   on path      pid  process, with what it started
    91.8 s      563  systemd › … › python3.14 › sleep 1.5m  asleep in clock_nanosleep 90.0 s
```
{: data-mark="4"}

[![The app's Time tab on the atd test: 92.2 s elapsed, a critical path of 91.8 s that is 98% asleep in clock_nanosleep, and one flame from systemd through python3.14 to sleep 1.5m.](/assets/images/rewind-nixos-atd-time-crop.png)](/assets/images/rewind-nixos-atd-time.png)
{: style="--image-width: 34rem"}

A faster CPU will never make this execution faster as it's dominated by the time spent asleep in `clock_nanosleep`.

A VM that can rewind time can also fast-forward it.

Rather than using this rich information to improve slow tests, it turns out that running the tests under Rewind itself is enough to make them faster, because the VM can skip over idle time. 🤦

Thank you Kiara for your contributions. Her efforts to upstream Rewind's VM driver into Nixpkgs will make it such that most tests can benefit from Rewind's speed and reproducibility without additional setup.

Your tests don't need a faster computer. They need a faster clock. ⏩
