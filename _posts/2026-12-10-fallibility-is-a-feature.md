---
layout: post
title: 'Fallibility is a feature'
date: 2026-12-10 10:00 -0800
excerpt_separator: <!--more-->
---

The Internet is abuzz about applying formal verification and proof assistants
to real-world software development.

<!--more-->

[Marc Brooker](https://x.com/MarcJBrooker) published a
[lease client](https://github.com/marcbrooker/lease-client): a lock with a timeout
for DynamoDB and Aurora DSQL, written in Rust, with a Lean proof, a model checker,
a deterministic simulation and mutation testing all integrated into the project.

[![A tweet by Marc Brooker announcing a blog post about building a Rust lease and lock client with proof, model checking, simulation and mutation testing, followed by a link to the marcbrooker/lease-client repository on GitHub.](/assets/images/brooker_lease_client_tweet.png)](https://x.com/MarcJBrooker/status/2127830016415416578)
{: style="--image-width: 24rem"}

That same week, Google published [Anneal](https://github.com/google/anneal): a verifier
that checks Rust against a spec written in Lean.

[![A tweet by Paige Bailey: "Check out Anneal, an open-source alpha from Google for formally verifying Rust programs in Lean 4. Formal verification + AI coding agents is a great match: you can verify code with a tiny, fenced TCB, so untrusted automations or agents can't reward-hack past the kernel." Below it is a link card for the google/anneal repository.](/assets/images/anneal_paige_bailey_tweet.png)](https://x.com/DynamicWebPaige/status/2130324838728544686)
{: style="--image-width: 24rem"}

Why all the hype?

The appeal is obvious: slap some theorem-proving software on top and suddenly you can claim the AI
_vibe-coded slop_ is the immaculate conception.

So far, I'm not convinced. In _the small_ (functions), formal verification has its place and can catch subtle bugs,
but in _the large_ (systems), the overhead and complexity often constrain what can be built and how quickly it can evolve.[^marc]

[^marc]: For what it's worth, Marc agrees. From the [write-up](https://brooker.co.za/blog/2026/11/30/correctness.html): "I wouldn't set this bar for most business logic code, but for lower-level implementations it seems to be the right one."

[![Bike fall meme in three panels. A cyclist rides along: "Vibe coding a CRUD app". The cyclist jams a stick into their own front wheel: "Put Lean in the loop". The cyclist lies on the ground clutching a knee: "Why is everything so complicated?"](/assets/images/fallibility_bike_fall_lean_meme.png)](/assets/images/fallibility_bike_fall_lean_meme.png)
{: style="--image-width: 22rem"}


> **Aside**
> What is [Lean](https://lean-lang.org)? A programming language that doubles as
> a proof checker. You write a claim about your program as a type and a proof
> as a term of that type, and a small kernel either accepts the proof or
> rejects it.
{: .alert .alert-note }

Let me explain what I mean by the overhead formal verification introduces.
My experience with agents has been bimodal.

Either I get the happy path with the errors swallowed or, when I put a
checker in the loop, the agent goes overboard and solves every edge case
no matter how unlikely.

```plotnine
import numpy as np
import pandas as pd
from plotnine import *

# A sketch of an opinion, not data: where agent-written code lands on
# "how much work went into making sure it cannot fail".
INK = "#010203"
x = np.linspace(-1.5, 11.5, 500)
bell = lambda mu, sd: np.exp(-0.5 * ((x - mu) / sd) ** 2)
curve = pd.DataFrame({"x": x, "y": bell(1.7, 0.75) + bell(8.3, 0.75)})
humps = pd.DataFrame({
    "x": [1.7, 8.3],
    "y": [1.1, 1.1],
    "label": ["vibe slop", "Lean, a model checker\nand thousands of proof obligations"],
})
middle = pd.DataFrame({
    "x": [5.0], "y": [0.6],
    "label": ["retry, refund, say sorry\n(where most software lives)"],
})
ends = pd.DataFrame({
    "x": [1.7, 8.3],
    "y": [-0.08, -0.08],
    "label": ["can fail, nobody checked", "cannot fail, says the prover"],
})

plot = (
    ggplot(curve, aes("x", "y"))
    + geom_area(fill="#9AA5B1", alpha=0.45)
    + geom_line(color=INK, size=0.7)
    + geom_segment(aes(x=-1.5, xend=11.5, y=0, yend=0), color=INK, size=0.5)
    + geom_segment(aes(x=5, xend=5, y=0.03, yend=0.5), color="#E45756",
                   linetype="dashed", size=0.7)
    + geom_text(humps, aes(label="label"), va="bottom", size=8, color=INK)
    + geom_text(middle, aes(label="label"), va="bottom", size=8, color="#E45756")
    + geom_text(ends, aes(label="label"), va="top", size=7.5, color=INK, alpha=0.75)
    + scale_x_continuous(limits=(-1.6, 11.6))
    + scale_y_continuous(limits=(-0.2, 1.42))
    + theme_void()
)
plot.width, plot.height = 7.0, 3.0
```
{: title="A hand-drawn distribution with two humps and an empty middle. The left hump is labelled vibe slop, the right hump is labelled Lean, a model checker and thousands of proof obligations. A dashed line in the empty middle is labelled retry, refund, say sorry, where most software lives."}

The hump in the middle is missing, and the middle is where most of the software we write lives.

The best example I know of the middle is the Amazon shopping cart from the
[Dynamo paper](https://www.allthingsdistributed.com/2007/10/amazons_dynamo.html).

The goal of the Amazon shopping cart is that an "Add to Cart" is never
lost, even in the presence of failures.

Without going too far into the weeds of the design, the trade-off is that
consistency is sacrificed and deleted items can reappear at checkout.

A potential failure case was known, and yet it was accepted as part of the system's design.[^rare]

[^rare]: It is also rare. In the Dynamo paper's 24-hour sample, 99.94% of cart requests saw exactly one version of the cart.

Why is that acceptable?

A person reviews the order before it is submitted, so resurrected items usually get caught.

Pat Helland and Dave Campbell cover the idea using apologies in software in [Building on Quicksand](https://arxiv.org/abs/0909.1788).
{: .aside}

If they happen not to notice, the system relies on a long-held human practice of apologizing.

_I'm sorry, here is a gift card._

That one apology stands in for the coordination it would take to keep every copy of the cart consistent, allowing for beauty and simplicity in the system's design.

## Humans are mushy

A prover lives in a binary world, and an agent working against one inherits it.
System designs are either correct or incorrect, complete or incomplete, robust or fragile.

All of this may age badly; the models are improving quickly.
{: .aside}

Humans understand context, and that failure is often inevitable.
We track [9s](https://en.wikipedia.org/wiki/High_availability#Percentage_calculation), understanding that perfection is unattainable and that even the best systems will occasionally fail.

Sometimes the only way to achieve a robust system is to accept that failures will happen and design around them rather than trying to eliminate every possible fault.

It is OK for the service to fail at that one moment when the solstice aligns with the stars and it's raining frogs.[^MTBF]

[^MTBF]: Understanding the [Mean Time Between Failures](https://en.wikipedia.org/wiki/Mean_time_between_failures), the average elapsed time between outages, is important, but past a certain point, cutting recovery time (MTTR) beats trying to push MTBF to infinity.

Humans are mushy. We forget, we retry, we shrug, we take the item back out
of the cart. Software built for mushy people gets to be simple, because the
people absorb the failures.

Embrace fallibility. There is no Lean proof for "I'm sorry."[^sorry]

[^sorry]: Funnily enough, in Lean, `sorry` is used as a placeholder for a proof that has not been written yet.