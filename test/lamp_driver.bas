' A throw through an erased disc must reach the lit wall.
LINE (0, 0)-(639, 399), night, BF
LINE (300, 40)-(320, 399), lamp, BF
wind = 0: roofX(1) = 95: roofY(1) = 300
roofX(2) = 600: roofY(2) = 300
Disc 160.2, 234.7, ink
Disc 160.2, 234.7, night
loser = Throw(1, 45, 100)
IF POINT(305, 149) = lamp THEN fails = fails + 1: Tell "FAIL: no hole in lit wall"
