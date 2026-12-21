# AdminPanel Mobile 0.69.0

## Disks and containers on the Performance screen (needs panel 7.9.54)
The web Dashboard's newest graphs (7.9.53) come to the phone:
- **Disk reads and writes:** bytes a second read from and written to the disks, as two lines, like the network.
- **Containers: CPU** and **Containers: memory:** a line per container, the 8 busiest in the time shown, each in its own colour with its value in the legend. CPU is in % of one core, so 200 % means two cores.
- The chips **Disk I/O** and **Containers** show just those. The summary table has disk reads and writes too.

Touching any graph still shows every graph at that moment, and the legend then gives each container's value then. Double-tap to zoom works on these graphs too.

The readings start when panel 7.9.53 is installed. With an older panel these graphs are not shown.

## Under the hood
- `lib/history.dart`: `dr` and `dw` (`diskKeys`, `hasDisk`); `ContainerSeries` and `ContainerSeriesList` (points `[t, cpu, mem]`); `fmtSize`; the words for `ctrcpu` and `ctrmem`.
- `lib/api.dart`: `metricsContainers`.
- `lib/performance_page.dart`: the network card became `_pairCard`, used for the disks too; `_ctrCard`. The chart painter draws any number of lines (`more`), a second line of any key (`key2`), with or without the shading. Shown with `features.metrics_containers`.
- Test `test/metrics_containers_test.dart` with 2 fixtures recorded from the panel.

## Fixed
- The analyzer's warning from 0.68.0, an unused variable in the Uptime summary (`lib/uptime_page.dart`).
