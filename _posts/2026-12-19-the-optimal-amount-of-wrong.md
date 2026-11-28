---
layout: post
title: 'The optimal amount of wrong'
date: 2026-12-19 09:00 -0800
excerpt_separator: <!--more-->
---
Statistics, and probability, are hard. They often work against our intuition.

I left a little aside in an earlier post about [deterministic preemption in Rewind]({% post_url 2026-12-17-deterministic-preemption-in-rewind %}) that I thought was rather counterintuitive and was nagging at me to explore further.

> More skid makes preemption cheaper, until we overshoot.

If anyone read that post, I can bet they glossed over that little remark but there's a lot of subtlety packed into it.

<!--more-->

Rather than elaborating more into what the CPU _skid_ is and how it affected our interrupt count guess, let's consider a concrete scenario by playing a small game: driving cars on an icy pier.

You're driving a rental car down a 1,000 metre pier to catch a ferry. You can park anywhere on the pier and walk the rest of the way.

The pier is icy and once you hit the brakes the car is going to _skid_.

We have to drive 10 cars down the pier and for our contrived scenario you have to pick a single spot to hit the brakes for all of them.

Seven cars skid 30 metres, two skid 70 metres and one skids 130 metres.

Every metre you walk costs you a point. If any car reaches the end of the pier, we've got to call a tow.

If a tow costs 500 points, can you get the total below 800?[^tow]

[^tow]: We'll see how much I'd be willing to pay for that tow.

{% include skid.html %}

Turns out that the optimal solution involves accepting <u>a little bit of wrong</u>, one car being towed, in order to minimize the total cost.

This was the challenge in [Rewind](https://rewindvm.dev).

We are trying to deliver interrupts to preempt the CPU at precise points in the guest execution without overshooting.
The CPU is executing instructions at full speed during the skid, so challenge becomes choosing when to request the interrupt such that the total cost of walking and retries is minimized.

These types of problems are known as _asymmetric loss functions_. Miss by a metre on one side and I pay a point. Miss by a metre on the other and I pay 500.

> **Tip**
> This problem is also known as the [newsvendor problem](https://en.wikipedia.org/wiki/Newsvendor_model).
> How many newspapers should I buy if an unsold paper costs me a dollar and a missed sale costs me nine?
> 
> The key idea is to balance the cost of overstocking against the cost of understocking.
{: .alert .alert-tip }

Rarely do we plan for the 90th percentile of outcomes. By definition, we tend to focus on the most likely scenarios so that would be the median, yet that's exactly what the optimal solution often requires.

In the newspaper example we should buy more if we had better than a 1 in 10 chance of selling an additional paper. With a 10% chance, the expected cost of understocking equals the expected cost of overstocking, leading us to order based on the 90th percentile of demand.

Turns out the same principle applies to the icy pier. By accepting that one car will be towed, I minimize the total cost for all ten cars, effectively planning for the 90th percentile of outcomes.

The solution to the icy pier problem is also based on the 90th percentile. Nine of the ten cars stop within 70m of the edge. We remove one extra meter to account for stopping _exactly_ on the edge and the optimal solution is to brake at 929.

Nine of my ten cars stop within 70 metres. I give myself one more metre since stopping _exactly_ at the edge earns me a tow. I hit the brakes at 929.

If I brake $$m$$ metres before the edge and skid $$s$$ metres, my bill is

$$
L(m,s) =
\begin{cases}
m-s & s < m \\
500 & s \geq m
\end{cases}
$$

We can visualize the total cost for every possible brake marker along the pier.

```plotnine
import pandas as pd
from plotnine import *

# Use the marker on the game's slider. The bumper must stop before metre 1,000.
skids = [30] * 7 + [70, 70, 130]
edge, tow = 1000, 500
rows = []
for marker in range(840, edge):
    margin = edge - marker
    walk = sum(max(margin - s, 0) for s in skids)
    tows = sum(s >= margin for s in skids)
    rows.append((marker, walk, tows, walk + tow * tows))
df = pd.DataFrame(rows, columns=["marker", "walk", "tows", "total"])
# Label the last safe marker for each skid distance. Beyond them all ten cars need a tow.
best = df[df.marker.isin(edge - s - 1 for s in skids)]
plot = (
    ggplot(df, aes("marker", "total"))
    + geom_ribbon(aes(ymin=0, ymax="walk"), fill="#65c4b9", alpha=0.5)
    + geom_ribbon(aes(ymin="walk", ymax="total"), fill="#ef9264", alpha=0.5)
    + geom_line(color=INK, size=0.9)
    + geom_point(data=best, color="#dd5526", size=3)
    + geom_text(aes(label="total"), data=best, nudge_y=420, nudge_x=-8, color=INK, size=12)
    + annotate("text", x=854, y=400, label="Walking", color=INK, size=11)
    + annotate("text", x=900, y=820, label="1 tow", color=INK, size=11)
    + annotate("text", x=949, y=820, label="3 tows", color=INK, size=11)
    + annotate("text", x=984.5, y=4500, label="10 tows", color=INK, size=11)
    + scale_x_continuous(breaks=[840, 869, 900, 929, 969, 999])
    + scale_y_continuous(breaks=range(0, 5001, 1000), expand=(0.03, 0))
    + labs(x="Brake marker on the pier (metres)", y="Points for ten cars")
    + theme(panel_grid_minor=element_blank())
)
plot.width, plot.height = 6.3, 4
```
{: title="At 500 points a tow, braking at metre 869 costs 830 with all cars dry. At 929 it costs 789 with one tow. At 969 it costs 1,507 with three tows. From 970 through 999 all ten cars need towing, for 5,000 points."}

We can use this graph to figure out where to hit the brakes if the tow truck driver changes his rates.

An increased tow price only affects the total cost at markers where I actually need a tow. At 869, none of the cars need towing, so the total cost remains unchanged regardless of the tow price.

If a tow costs $$t$$ points, my total bill at each marker is

$$
\begin{array}{rcl}
C_{869}(t) & = & 830 \\
C_{929}(t) & = & 289 + t \\
C_{969}(t) & = & 7 + 3t
\end{array}
$$

The tow price at which I break earlier than 869 is anything more than 541 points.

$$
289 + t = 830 \implies t = 541
$$

The cost of replay in Rewind was such that we preferred the 90th percentile of skids at the risk of occasionally needing a tow.[^lie]

[^lie]: Actually Rewind does an adaptive strategy based on the observed skids, rather than strictly aiming for the 90th percentile but 🤷

As software engineers  we spend a considerable amount of time trying to eliminate the possibility of being wrong.
Perhaps we should spend a little more time making it cheaper to be wrong.

The optimal amount of wrong might surprise you. [Fallability is a feature]({% post_url 2026-12-10-fallibility-is-a-feature %}).