"""Authored chapter geography. Coordinates match chapter roster and story events."""
class Board:
    def __init__(self, width, height, base="grass"):
        self.width, self.height = width, height
        self.cells = {(x, y): base for y in range(height) for x in range(width)}

    def box(self, x0, y0, x1, y1, kind):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.cells[x, y] = kind

    def points(self, kind, *cells):
        for cell in cells:
            self.cells[cell] = kind

    def room(self, x0, y0, x1, y1, doors=()):
        self.box(x0, y0, x1, y1, "wall")
        self.box(x0+1, y0+1, x1-1, y1-1, "floor")
        self.points("stone", *doors)

    def patch(self, x, y, width, height, atlas_x, atlas_y, terrain="building"):
        for dy in range(height):
            for dx in range(width):
                self.cells[x+dx, y+dy] = (0, atlas_x+dx, atlas_y+dy, terrain)


def chapel():
    b = Board(18, 16)
    # Open orchard on the west; flower court in front of the warm stone chapel.
    b.points("trees", (0,0),(1,0),(0,1),(1,2),(0,3),(2,3),(0,5),(1,6),
             (0,12),(1,13),(0,14),(0,15),(16,0),(17,1),(17,4),(17,7))
    b.box(4,0,5,6,"road")
    b.box(4,4,13,5,"road")
    b.box(7,1,10,2,"flowers")
    b.points("trees", (6,1),(11,1),(14,2),(15,4))
    b.room(2,6,15,14,[(4,6),(13,6),(2,9),(15,12),(8,14)])
    # Arcaded front hall and two entrances; the rear ward has two doors.
    b.box(3,10,14,10,"wall")
    b.points("stone",(7,10),(10,10))
    b.points("column",(5,7),(8,7),(11,7),(5,12),(12,12))
    b.box(16,9,17,13,"road")
    b.points("exit",(8,12),(7,13),(10,13))
    return b


def shrine():
    b = Board(19,16,"mountain")
    # A broken sanctuary built into the mountain; no forest-picture frame.
    b.box(1,12,16,15,"grass")
    b.box(2,13,15,14,"road")
    b.room(3,2,16,11,[(13,2),(14,11),(4,11),(8,11),(16,8)])
    b.box(4,4,7,4,"wall")
    b.box(7,5,7,7,"wall")
    b.box(8,5,15,7,"mosaic")
    b.points("column",(9,4),(12,6),(9,8),(6,9))
    b.points("rubble",(11,9),(15,10),(10,3),(15,5),(8,10))
    b.points("wall",(4,10),(5,10),(5,11))
    b.points("stone",(5,7),(4,9),(13,3))
    b.box(12,0,14,2,"floor") # Mountain passage for the reinforcements.
    b.points("wall",(12,0),(14,0),(12,1),(14,2))
    b.box(1,8,2,12,"road") # West exterior evacuation path.
    b.points("exit",(2,13))
    b.points("peak",(0,0),(1,0),(2,0),(17,1),(18,2),(17,5),(18,6),(0,7),(18,10))
    b.points("trees",(0,14),(1,15),(17,14),(18,15))
    return b


def market():
    b = Board(20,16)
    b.box(6,0,12,15,"road")
    b.box(6,7,14,12,"stone")
    b.room(14,1,18,8,[(14,4),(16,8)])
    b.box(14,7,14,8,"wall") # Optional maintenance entrance, never the main route.
    b.box(1,2,8,2,"wall"); b.box(11,2,13,2,"wall")
    b.points("stone",(9,2),(10,2),(16,3),(13,7),(13,4))
    # Distinct west workshop, southern storefronts, eastern unloading sheds.
    b.patch(1,4,2,2,0,19)
    b.box(2,6,5,9,"stone")
    b.patch(1,11,2,2,2,19)
    b.patch(15,10,2,2,0,21)
    b.box(13,9,14,14,"road")
    b.box(1,0,5,1,"stone")
    b.points("trees",(0,4),(0,9),(0,14),(19,3),(19,6),(19,14))
    b.points("flowers",(2,10),(4,10),(17,14))
    return b


def ferry():
    b = Board(21,16)
    # Curving river, reed pockets, a narrow embankment and one upstream crossing.
    for y in range(16):
        left = 10 if y < 2 else 9 if y < 12 else 10
        right = 14 if y < 7 else 15
        b.box(left,y,right,y,"river")
        b.cells[left,y] = "river_edge_w"
        b.cells[right,y] = "river_edge_e"
    b.box(9,3,14,3,"bridge")
    b.box(9,11,11,11,"pier")
    b.box(7,0,8,13,"road")
    b.box(2,10,8,12,"road")
    b.room(4,4,6,7,[(6,5),(5,7)])
    b.box(10,12,14,15,"river")
    b.points("reeds",(8,1),(8,2),(8,7),(8,9),(9,13),(9,14),(15,4),(16,8),(16,10),(16,14))
    b.points("trees",(0,0),(1,0),(0,1),(2,2),(3,3),(1,6),(2,8),(3,8),
             (4,9),(6,13),(17,4),(18,3),(19,5),(18,11),(17,13),(0,14))
    b.box(17,0,20,1,"trees")
    b.box(0,15,7,15,"trees")
    return b


def fortress():
    b = Board(21,17)
    # Actual fort walls and timber store rooms, opening onto an eastern slope.
    b.room(1,1,18,14,[(18,13),(10,14)])
    b.box(2,4,16,4,"wall")
    b.points("floor",(6,4),(9,4),(15,4))
    b.box(7,5,7,12,"wall")
    b.points("floor",(7,6),(7,10),(7,12))
    b.box(2,9,6,9,"wall"); b.points("floor",(5,9))
    b.box(2,5,6,8,"timber")
    b.box(2,10,6,13,"timber")
    b.box(8,8,15,11,"grass")
    b.box(11,7,12,12,"stone")
    b.box(13,5,13,7,"wall")
    b.points("column",(10,6),(14,6),(16,9))
    b.box(19,9,20,16,"road")
    b.points("road",(18,15),(17,15))
    b.points("exit",(19,14),(20,14))
    b.points("trees",(0,0),(1,0),(3,0),(6,0),(12,0),(16,0),(20,1),
             (20,3),(19,5),(0,12),(0,15),(1,16),(5,16),(8,16),(13,16),(16,16))
    return b


BUILDERS = {2: chapel, 3: shrine, 4: market, 5: ferry, 6: fortress}
