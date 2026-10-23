# Diagonals review 3 — motion

Independent `art_critic` reviewed actual 30 fps simulation samples across twelve
seconds in `build/diagonals/round-3/`: default, Threads, Pixel Sunset, Neon Current
and Velvet, plus Golden Hour's revised print treatment. Samples were taken at
frames 0, 30, 90, 180 and 360; they are not a continuous frame-pacing benchmark.

Strengths: gentle coherent default motion, connected weave, readable pixel stars,
and distinct dark Velvet versus bright Neon. No sampled reset or uncovered edge.

The critic found a concrete defect: all five Neon Flow images had identical hashes.
Implemented before round 4: longitudinal Flow now moves the ribbon contours even
without motifs. An automated regression compares real shader output at two times
for each sampled animated preset. Risograph dots and motif proportions were retained.

Remaining: physical mixed-scale weave shimmer and consecutive-frame pixel crawling
need hardware review. Sparse stills cannot certify either.
