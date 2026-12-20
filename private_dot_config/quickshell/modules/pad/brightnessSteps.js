.pragma library

// Brightness tile cycle (round 2 spec): a click walks 25/50/75/100,
// always to the next step above the current value, wrapping past 100
// back to 25. current is the percentage Brightness.brightness reports.
function next(current) {
    const steps = [25, 50, 75, 100]
    for (let i = 0; i < steps.length; ++i)
        if (steps[i] > current)
            return steps[i]
    return steps[0]
}
