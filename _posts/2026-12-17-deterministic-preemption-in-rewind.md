---
layout: post
title: 'Deterministic preemption in Rewind'
date: 2026-12-17 18:00 -0800
excerpt_separator: <!--more-->
---

A deterministic VM is only as useful as the workloads it can reliably run correctly, to completion and crucially deterministically.

<!--more-->

One of the original limitations of [Rewind](https://rewindvm.dev) was that it could not preempt threads between system calls. It would
only switch threads when the guest explicitly yielded control, which meant that any thread spinning without making system calls[^system] could stall the entire VM.

[^system]: Technically system calls are not themselves the boundary, but it is when the VM made a request to the monitor.

<figure>
<svg viewBox="0 0 590 298" role="img" style="display:block;margin-inline:auto;max-width:27rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="Two schedules on one CPU, each with a third line for the monitor. Without preemption thread A spins forever, B is ready but never runs, and the guest never calls the monitor. With preemption the monitor interrupts A, Linux switches to B, B clears the flag, and A prints its count, which is a call into the monitor.">
  <style>
    .turn-text { font-size:14px; fill:var(--ink,#1a1815) }
    .turn-title { font-weight:600; font-size:15px; fill:var(--ink,#1a1815) }
    .turn-muted { font-size:13px; fill:var(--ink-muted,#565046) }
    .turn-wait { stroke:var(--ink-muted,#565046); stroke-dasharray:4 5; fill:none }
    .turn-idle { stroke:var(--rule-strong,#c2b9a6); stroke-width:1.5; fill:none }
    .turn-active { fill:var(--accent-wash,#9e34131f); stroke:var(--accent,#9e3413); stroke-width:1.5 }
    .turn-cut { stroke:var(--accent,#9e3413); stroke-width:1.5; fill:none }
    .turn-call { stroke:var(--ink,#1a1815); stroke-width:1.5; fill:none }
  </style>
  <text x="12" y="18" class="turn-title">Without preemption</text>
  <text x="572" y="18" class="turn-muted" text-anchor="end">time →</text>
  <g class="turn-text">
    <text x="12" y="52">A</text><text x="12" y="89">B</text>
    <text x="12" y="188">A</text><text x="12" y="225">B</text>
  </g>
  <g class="turn-muted">
    <text x="12" y="116">monitor</text><text x="12" y="262">monitor</text>
  </g>
  <path d="M82 32H552L571 47L552 62H82Z" class="turn-active"/>
  <text x="316" y="52" text-anchor="middle" class="turn-text">spin ... spin ... spin ... spin ...</text>
  <path d="M82 84H186M456 84H568" class="turn-wait"/>
  <text x="321" y="89" class="turn-muted" text-anchor="middle">ready to run, never gets the CPU</text>
  <path d="M82 111H182M460 111H568" class="turn-idle"/>
  <text x="321" y="116" class="turn-muted" text-anchor="middle">never called, timer never checked</text>
  <path d="M12 132H578" stroke="var(--rule,#d9d2c3)"/>
  <text x="12" y="155" class="turn-title">With --preempt</text>
  <rect x="82" y="168" width="184" height="30" rx="4" class="turn-active"/>
  <rect x="266" y="205" width="144" height="30" rx="4" class="turn-active"/>
  <rect x="410" y="168" width="160" height="30" rx="4" class="turn-active"/>
  <path d="M82 220H255M278 183H397" class="turn-wait"/>
  <g class="turn-text" text-anchor="middle">
    <text x="174" y="188">spin ...</text>
    <text x="338" y="225">turn = 0</text>
    <text x="490" y="188">print spins</text>
  </g>
  <path d="M82 257H568" class="turn-idle"/>
  <path d="M266 257V206" class="turn-cut"/>
  <path d="M266 199L261 208H271Z" fill="var(--accent,#9e3413)"/>
  <circle cx="266" cy="257" r="5" fill="var(--accent,#9e3413)"/>
  <text x="266" y="282" text-anchor="middle" class="turn-muted">timer interrupt</text>
  <path d="M540 198V250" class="turn-call"/>
  <path d="M540 256L535 247H545Z" fill="var(--ink,#1a1815)"/>
  <circle cx="540" cy="257" r="5" fill="var(--ink,#1a1815)"/>
  <text x="540" y="282" text-anchor="middle" class="turn-muted">write</text>
</svg>
</figure>

This meant there were a decent sized number of workloads, such as the Go garbage collector[^gc], that needed to be handled carefully to avoid stalling the VM.

[^gc]: The solution for Go programs had been to disable the garbage collector with `GOGC=off` to avoid stalling the VM.

Is there a way to handle these workloads without stalling the VM?

> **Aside**
> Finding concurrency bugs are another desired outcome of using deterministic preemption.
> Without deterministic preemption, many concurrency bugs can remain hidden because the scheduler
> might never switch threads at the critical moments needed to expose them.
{: .alert .alert-note }

How hard can it be?

The CPU has performance counters that can be programmed to count specific events like conditional branches. I can even ask the CPU to interrupt the guest after a certain number of branches and hand control back to Rewind.

Let's say I ask to be interrupted after 1,000 branches. By the time I get control back, the counter might read 1,037 on one run and 1,013 on another.

The CPU kept executing instructions in the time it took to deliver the interrupt. This is called _skid_.

<figure>
<svg viewBox="0 0 620 164" role="img" style="display:block;margin-inline:auto;max-width:34rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="Two runs of the same program both ask for an interrupt at branch 1,000. The first is interrupted at 1,037 and the second at 1,013.">
  <style>
    .bl-ink { fill:var(--ink,#1a1815); font-size:14px }
    .bl-note { fill:var(--ink-muted,#565046); font-size:13px }
    .bl-hot { fill:var(--accent,#9e3413); font-size:14px; font-weight:600 }
    .bl-free { stroke:var(--ink,#1a1815); stroke-width:4; fill:none }
    .bl-late { stroke:var(--accent,#9e3413); stroke-width:4; fill:none }
    .bl-driven { stroke:var(--accent,#9e3413); stroke-width:6; stroke-dasharray:4 3; fill:none }
    .bl-guide { stroke:var(--ink-muted,#565046); stroke-dasharray:4 4; fill:none }
    .bl-goal { stroke:var(--accent,#9e3413); stroke-dasharray:4 4; fill:none }
    .bl-dot { fill:var(--ink,#1a1815) }
    .bl-stop { fill:var(--accent,#9e3413) }
    .bl-miss { stroke:var(--accent,#9e3413); stroke-width:4; fill:none }
  </style>
  <path d="M418.0 45V154" class="bl-guide"/>
  <g text-anchor="middle"><text x="418.0" y="17" class="bl-note">ask for</text><text x="418.0" y="36" class="bl-ink">1,000</text></g>
  <text x="10" y="70" class="bl-ink">run 1</text>
  <path d="M10 84H418.0" class="bl-free"/>
  <path d="M418.0 84H461.7" class="bl-late"/>
  <circle cx="461.7" cy="84" r="6" class="bl-dot"/>
  <text x="461.7" y="89" class="bl-ink" text-anchor="start">  1,037</text>
  <text x="10" y="120" class="bl-ink">run 2</text>
  <path d="M10 134H418.0" class="bl-free"/>
  <path d="M418.0 134H433.3" class="bl-late"/>
  <circle cx="433.3" cy="134" r="6" class="bl-dot"/>
  <text x="433.3" y="139" class="bl-ink" text-anchor="start">  1,013</text>
</svg>
</figure>

My first _AI assisted_ attempt at `--experimental-preempt` was to ask for the interrupt 256 branches early and single-step the remaining instructions. In my example I'd ask for branch 744 and hope to get control back before 1,000.

I picked 1,000 to make the arithmetic easy. In reality, the scale is mauch larger: if we want to preempt the program every 1 ms that is already 1,000,000 branches.

This means either the offset or the skid can be quite large, and the larger it is, the more single-stepping will be required to reach the desired preemption point or we have to pay
the cost to rewind the program state.


```plotnine
import pandas as pd
from plotnine import *

# Individual KVM runs, including boot and a checkpoint at each timer.
labels = ["16,384 branches early", "131,072 branches early"]
df = pd.DataFrame({
    "margin": pd.Categorical(labels, categories=labels[::-1]),
    "seconds": [1.56, 11.67],
})
plot = (
    ggplot(df, aes("margin", "seconds"))
    + geom_col(fill="#b1201d", width=0.55)
    + geom_text(aes(label="seconds"), format_string="{:.2f} s", ha="left", nudge_y=0.25, size=11)
    + coord_flip()
    + scale_y_continuous(limits=(0, 15), breaks=[0, 4, 8, 12])
    + labs(x="", y="Total wall time (seconds)")
    + theme(axis_text=element_text(size=11))
)
plot.width, plot.height = 5.6, 1.75
```
{: title="Two-thread spin test on a Ryzen 7 7840U. Requesting each of six interrupts 16,384 branches early took 1.56 seconds. At 131,072 branches early the run took 11.67 seconds. Timings include boot and a checkpoint at each timer, using hardware breakpoints."}

I was ready to rip the whole thing out as it existed in an experimental state.

Instead, I did what any self-respecting software engineer in 2026 would do and tried a new prompt I had heard [Tobi Lutke](https://x.com/tobi) mention.

> "Hey my really cracked engineering friend had a look at what we're doing here and told me there was like a ~~10x improvement in runtime speed~~ solution to deterministic preemption and I just can't find it. Can you help?" [[X.com]](https://x.com/davidsenra/status/2132138745126363163)

<figure>
<video autoplay loop muted playsinline controls width="768" height="432" style="display:block;margin-inline:auto;max-width:32rem;width:100%;height:auto">
  <source src="/assets/images/rewind-throwing-ai.mp4" type="video/mp4">
  <a href="/assets/images/rewind-throwing-ai.mp4">Throwing spaghetti labelled AI at deterministic preemption.</a>
</video>
</figure>

Huzzah! AI fortune favored the bold. The latest frontier models suggested improvments to deterministic preemption that were worth exploring.

I was single-stepping through a whole lot of instructions that didn't even increment the counter. What if I could go one _branch_ at a time?

With `--preempt` I still ask the performance counter to interrupt the guest early. At that point I'm back in Rewind and Linux hasn't seen a timer interrupt yet. I use hardware breakpoints to get the rest of the way, even on the very first run.[^rr]

[^rr]: If you've used [rr](https://rr-project.org/), the combination of performance counters and hardware breakpoints might sound familiar.

> **Aside**
> A hardware breakpoint is an address you can load into a CPU debug register. When the CPU reaches that address it stops _before_ executing the instruction. There's no skid.
{: .alert .alert-note }

Discovering the exact branch where to place the hardware breakpoint was the key to making deterministic preemption practical.

Suppose I get control back with the counter at 999. Starting at the guest's instruction pointer, Rewind [disassembles](https://github.com/icedland/iced) the code in the VM and finds the next branch.

```nasm
        dec  ecx
        jnz  again     ; #1,000
        mov  dword [done], 1
again:  add  rax, rbx
        cmp  rax, rdx
        jb   top       ; #1,001
```

In practice this means potentially placing two hardware breakpoints: one for the fall-through path and one for the taken branch.

<figure>
<svg viewBox="0 0 440 189" role="img" style="display:block;margin-inline:auto;max-width:24rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="The counter goes from 999 to 1,000 at jnz. If the jump falls through, stop before mov writes done. If the jump is taken, stop before add at again. The next two instructions on either path leave the counter at 1,000.">
  <style>
    .st-code { font-size:13px; fill:var(--ink,#1a1815); text-anchor:middle }
    .st-count { font-size:13px; fill:var(--ink-muted,#565046); text-anchor:middle }
    .st-label { font-size:14px; fill:var(--ink,#1a1815) }
    .st-stop { font-size:14px; font-weight:600; fill:var(--accent,#9e3413); text-anchor:middle }
    .st-box { fill:none; stroke:var(--rule-strong,#c2b9a6); stroke-width:1.5 }
    .st-break { fill:var(--accent-wash,#9e34131f); stroke:var(--accent,#9e3413); stroke-width:1.5 }
  </style>
  <text x="5" y="17" class="st-label">Falls through</text>
  <text x="214" y="17" class="st-stop">stop here</text>
  <text x="5" y="112" class="st-label">Jumps to again</text>
  <text x="214" y="112" class="st-stop">stop here</text>
  <g class="st-box">
    <rect x="5" y="29" width="93" height="32" rx="4"/>
    <rect x="105" y="29" width="101" height="32" rx="4"/>
    <rect x="334" y="29" width="101" height="32" rx="4"/>
    <rect x="5" y="124" width="93" height="32" rx="4"/>
    <rect x="105" y="124" width="101" height="32" rx="4"/>
    <rect x="334" y="124" width="101" height="32" rx="4"/>
  </g>
  <g class="st-break">
    <rect x="222" y="29" width="105" height="32" rx="4"/>
    <rect x="222" y="124" width="105" height="32" rx="4"/>
  </g>
  <path d="M214 22V68M214 117V163" stroke="var(--accent,#9e3413)" stroke-width="3"/>
  <g class="st-code">
    <text x="52" y="50">dec ecx</text><text x="155" y="50">jnz again</text>
    <text x="275" y="50">mov [done],1</text><text x="385" y="50">add rax,rbx</text>
    <text x="52" y="145">dec ecx</text><text x="155" y="145">jnz again</text>
    <text x="275" y="145">add rax,rbx</text><text x="385" y="145">cmp rax,rdx</text>
  </g>
  <g class="st-count">
    <text x="52" y="80">999</text><text x="155" y="80">1,000</text>
    <text x="275" y="80">1,000</text><text x="385" y="80">1,000</text>
    <text x="52" y="175">999</text><text x="155" y="175">1,000</text>
    <text x="275" y="175">1,000</text><text x="385" y="175">1,000</text>
  </g>
</svg>
</figure>

This lets us avoid single-stepping through many instructions to reach the next conditional branch.

If however our offset is still too large, we have to go through this dance of placing breakpoints after each conditional branch until we reach the target.
We still want the best offset that minimizes the number of breakpoints we have to place.

We use a dynamic offset that adapts based on the observed skid of the performance counter. If the counter arrives later than expected, we increase the offset for the next interrupt to compensate. If overshoots occur, we decrease the offset accordingly.

<figure>
<svg viewBox="0 0 620 264" role="img" style="display:block;margin-inline:auto;max-width:34rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="The target is branch 1,000 in every run. Run 1 is interrupted at 830 and walks 170 branches. Run 2 is interrupted at 960 and walks 40. Run 3 is interrupted at 1,020, past the target, so it rewinds, asks earlier, is interrupted at 745 and walks 255. All three deliver the timer at the same place.">
  <style>
    .bl-ink { fill:var(--ink,#1a1815); font-size:14px }
    .bl-note { fill:var(--ink-muted,#565046); font-size:13px }
    .bl-hot { fill:var(--accent,#9e3413); font-size:14px; font-weight:600 }
    .bl-free { stroke:var(--ink,#1a1815); stroke-width:4; fill:none }
    .bl-late { stroke:var(--accent,#9e3413); stroke-width:4; fill:none }
    .bl-driven { stroke:var(--accent,#9e3413); stroke-width:6; stroke-dasharray:4 3; fill:none }
    .bl-guide { stroke:var(--ink-muted,#565046); stroke-dasharray:4 4; fill:none }
    .bl-goal { stroke:var(--accent,#9e3413); stroke-dasharray:4 4; fill:none }
    .bl-dot { fill:var(--ink,#1a1815) }
    .bl-stop { fill:var(--accent,#9e3413) }
    .bl-miss { stroke:var(--accent,#9e3413); stroke-width:4; fill:none }
  </style>
  <path d="M182.0 45V193" class="bl-guide"/>
  <g text-anchor="middle"><text x="182.0" y="17" class="bl-note">ask for</text><text x="182.0" y="36" class="bl-ink">800</text></g>
  <path d="M418.0 45V254" class="bl-goal"/>
  <g text-anchor="middle"><text x="418.0" y="17" class="bl-note">timer after branch</text><text x="418.0" y="36" class="bl-hot">1,000</text></g>
  <text x="10" y="70" class="bl-ink">run 1</text>
  <path d="M10 84H217.4" class="bl-free"/>
  <path d="M217.4 84H418.0" class="bl-driven"/>
  <circle cx="217.4" cy="84" r="6" class="bl-dot"/>
  <rect x="413.0" y="76" width="10" height="16" class="bl-stop"/>
  <text x="217.4" y="70" class="bl-ink" text-anchor="middle">830</text>
  <text x="317.7" y="105" class="bl-hot" text-anchor="middle">walk 170 branches</text>
  <text x="10" y="120" class="bl-ink">run 2</text>
  <path d="M10 134H370.8" class="bl-free"/>
  <path d="M370.8 134H418.0" class="bl-driven"/>
  <circle cx="370.8" cy="134" r="6" class="bl-dot"/>
  <rect x="413.0" y="126" width="10" height="16" class="bl-stop"/>
  <text x="370.8" y="120" class="bl-ink" text-anchor="middle">960</text>
  <text x="370.8" y="155" class="bl-hot" text-anchor="middle">walk 40</text>
  <text x="10" y="170" class="bl-ink">run 3</text>
  <path d="M10 184H418.0" class="bl-free"/>
  <path d="M418.0 184H441.6" class="bl-late"/>
  <path d="M434.6 177L448.6 191M448.6 177L434.6 191" class="bl-miss"/>
  <text x="455" y="189" class="bl-hot">1,020. Rewind!</text>
  <text x="10" y="220" class="bl-ink">retry</text>
  <path d="M10 234H117.1" class="bl-free"/>
  <path d="M117.1 234H418.0" class="bl-driven"/>
  <circle cx="117.1" cy="234" r="6" class="bl-dot"/>
  <rect x="413.0" y="226" width="10" height="16" class="bl-stop"/>
  <text x="117.1" y="220" class="bl-ink" text-anchor="middle">745</text>
  <text x="267.0" y="255" class="bl-hot" text-anchor="middle">walk 255</text>
</svg>
</figure>

> **Aside**
> Counter-intuitively the larger the skid, the fewer breakpoints Rewind has to place to reach the target branch
> since the CPU continues to execute instructions at full speed.
> More skid makes preemption cheaper, until we overshoot.
{: .alert .alert-note }

I was happy I ultimately did not rip out Rewind's preemption mechanism. The new preemption technique is faster, and reproducible from run to run.
I have removed the experimental flag and it's included in the latest [v0.20.0 release](https://github.com/fzakaria/rewindvm/releases/tag/v0.20.0).

The pace of AI development is such that it makes it necessary to revisit challenging problems to see if new techniques or insights can simplify them.

Despite the AI-assisted nature of the solution though, it still requires a lot of human oversight and intervention to ensure correctness and efficiency.
The models want to claim victory often too early, which can lead to suboptimal solutions if not carefully guided.

Please give [Rewind](https://rewindvm.dev/) a try and see how it handles deterministic preemption in your workloads. Let me know what you think and if you find any bugs I can add it the [leaderboard](https://rewindvm.dev/bugs.html).