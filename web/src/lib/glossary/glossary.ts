export interface FieldEntry {
  label: string;
  help: string;
}

export interface ListEntry {
  label: string;
  code: string;
  help: string;
  group?: string;
}

export interface TermEntry {
  term: string;
  help: string;
}

export interface GroupEntry {
  label: string;
  help: string;
}

export const GLOSSARY = {
  breeding_groups: {
    none: { label: "Hors nidification", help: "Oiseau vu en dehors de la période de reproduction." },
    possible: { label: "Nidification possible", help: "L'oiseau est là au bon moment, dans un milieu favorable, sans autre indice." },
    probable: { label: "Nidification probable", help: "Comportements d'oiseaux installés : un nid est probablement proche." },
    certain: { label: "Nidification certaine", help: "Preuve de reproduction : nourrissage, nid occupé, œufs, poussins ou jeunes volants." },
  },
  fields: {
    sheet_type: { label: "Type de fiche", help: "« Nid » dès que vous avez vu au moins un œuf ou un poussin. Sinon « Couple cantonné » : un couple reste sur le même secteur (parades, apports de proies), mais aucun œuf ni poussin n'a été vu." },
    nest_type: { label: "Type de nid", help: "D'où viennent les poussins suivis sur cette fiche. Dans presque tous les cas : « Nid naturel »." },
    habitat: { label: "Type de culture", help: "Culture ou milieu dans lequel le nid est installé : blé, orge, prairie, friche…" },
    local_code: { label: "Code local", help: "Repère libre, choisi par le responsable de secteur pour retrouver ses nids (ex. « Toul-26-3 », proposé automatiquement). Facultatif." },
    national_code: { label: "Code national", help: "Identifiant calculé automatiquement pour la base nationale busards : année, espèce, commune et lettre d'ordre. Rien à saisir." },
    status: { label: "Statut", help: "Étape du suivi : supposé, localisé, jalonné (piquets posés pour repérer le nid), protégé (enclos posé), puis envol des jeunes ou échec." },
    harvest_precision: { label: "Précision de la date de moisson", help: "Sans le jour exact de la moisson, notez une date repère et dites si la moisson a eu lieu avant ou après cette date." },
    brood_stage: { label: "Stade de la nichée à la première visite", help: "Ce que vous avez vu au premier passage, en quelques mots (ex. « 2 œufs et 3 jeunes de 10 à 15 j »)." },
    laying_code: { label: "Nombre d'œufs : comment le savez-vous ?", help: "« Œufs vus et comptés » si vous avez compté les œufs vous-même. « Nombre déduit » si le nombre est estimé sans avoir vu les œufs, par exemple d'après les poussins." },
    protection_method: { label: "Méthode de protection", help: "Ce qui a été fait pour que le nid survive à la moisson ou aux prédateurs. Une seule méthode : la principale." },
    stakes: { label: "Jalons posés", help: "Jalons : piquets plantés près du nid pour que l'agriculteur et les bénévoles le repèrent dans la culture." },
    moves: { label: "Déplacements (m)", help: "Si le nid a été déplacé, par exemple hors du passage de la moissonneuse : distance de chaque déplacement, en mètres." },
    adult_identity: { label: "Bague ou marque", help: "Certains busards portent une bague à la patte ou des marques colorées sur les ailes (marques alaires). Indiquez ce que vous avez vu." },
    tag_code: { label: "Code de la marque alaire (aile gauche d'abord)", help: "Lettres ou chiffres lus sur les marques des ailes. Notez d'abord l'aile gauche de l'oiseau, puis la droite." },
    melanistic: { label: "Plumage sombre (mélanique)", help: "Forme rare au plumage presque entièrement noir, surtout chez le busard cendré." },
    wing_mm: { label: "Aile pliée (mm)", help: "Longueur de l'aile repliée, du poignet au bout de la plus longue plume. Elle sert à estimer l'âge du poussin." },
    chicks_ringed: { label: "Bagués", help: "Poussins équipés d'une bague à la patte par un bagueur habilité." },
    drone_used: { label: "Nid cherché au drone", help: "Un drone a survolé la culture pour repérer le nid d'en haut, sans la piétiner." },
    drone_flights: { label: "Nombre de survols du drone", help: "Combien de vols de drone ont été nécessaires pour ce nid." },
    harvest_on: { label: "Date de la moisson", help: "Jour où la culture autour du nid a été récoltée." },
    eggs_unhatched: { label: "Œufs non éclos", help: "Œufs restés dans le nid sans donner de poussin." },
    fledged_before_harvest: { label: "Jeunes envolés avant la moisson", help: "Jeunes qui volaient déjà quand la culture a été récoltée." },
    fledged_after_harvest: { label: "Jeunes envolés après la moisson", help: "Jeunes qui ont pris leur envol après la récolte, grâce à la protection." },
    fledged_ringed: { label: "Jeunes bagués parmi les envolés", help: "Parmi les jeunes envolés, combien portent une bague." },
    failure_cause: { label: "Cause de l'échec", help: "En quelques mots : prédation, abandon, moisson, météo…" },
    protection_installed_on: { label: "Protection posée le", help: "Date de pose de l'enclos, du grillage ou des jalons." },
    protection_removed_on: { label: "Protection retirée le", help: "Date à laquelle la protection a été enlevée, après l'envol ou l'échec." },
  },
  lists: {
    sheet_type: {
      NID: { label: "Nid avec œufs ou poussins", code: "", help: "Au moins un œuf ou un poussin a été vu." },
      CPL: { label: "Couple cantonné (sans œufs ni poussins)", code: "CPL", help: "Un couple fréquente le secteur, mais aucun œuf ni poussin n'a été vu." },
    },
    nest_type: {
      birth: { label: "Nid naturel", code: "", help: "Cas le plus courant : les poussins sont nés dans ce nid." },
      host: { label: "Nid d'accueil", code: "Accueil", help: "Nid qui a reçu des poussins venus d'un autre nid (adoption)." },
      care_center: { label: "Centre de soins", code: "CDS", help: "Poussins élevés dans un centre de soins pour la faune sauvage." },
      hack: { label: "Élevage au taquet", code: "Taquet", help: "Jeunes placés sur une structure d'élevage en plein air et nourris sans contact humain jusqu'à l'envol." },
      release_site: { label: "Site de lâcher", code: "", help: "Lieu où des jeunes élevés en centre de soins ou au taquet sont relâchés." },
    },
    habitat: {
      AVO: { label: "Avoine", code: "AVO", help: "" },
      BAB: { label: "Bande-abri", code: "BAB", help: "Bande de végétation laissée en bordure de champ pour abriter la faune." },
      BLE: { label: "Blé (non barbu)", code: "BLE", help: "" },
      BLB: { label: "Blé barbu", code: "BLB", help: "" },
      CIV: { label: "CIVE (culture intermédiaire à vocation énergétique)", code: "CIV", help: "Culture semée entre deux cultures principales, récoltée pour produire du biogaz." },
      COL: { label: "Colza", code: "COL", help: "" },
      CF: { label: "Coupe forestière", code: "CF", help: "" },
      DAC: { label: "Dactyle", code: "DAC", help: "Graminée fourragère." },
      FET: { label: "Fétuque", code: "FET", help: "Graminée fourragère." },
      FRI: { label: "Friche", code: "FRI", help: "" },
      PRA: { label: "Graminées diverses (prairie)", code: "PRA", help: "" },
      JAC: { label: "Jachère", code: "JAC", help: "Champ laissé au repos, sans culture cette année." },
      LAH: { label: "Lande humide (bruyères, molinie, bourdaine)", code: "LAH", help: "" },
      LAS: { label: "Lande sèche (genêts, ajoncs, bruyère)", code: "LAS", help: "" },
      LUZ: { label: "Luzerne", code: "LUZ", help: "" },
      MAR: { label: "Marais", code: "MAR", help: "" },
      ORP: { label: "Orge de printemps", code: "ORP", help: "" },
      ORH: { label: "Orge d'hiver", code: "ORH", help: "" },
      PIN: { label: "Pinède d'âge indéterminé", code: "PIN", help: "" },
      POI: { label: "Pois", code: "POI", help: "" },
      RAY: { label: "Ray-grass", code: "RAY", help: "Graminée fourragère." },
      FEU: { label: "Régénération de feuillus", code: "FEU", help: "" },
      RON: { label: "Roncier, soude, clématite (buisson)", code: "RON", help: "" },
      ROS: { label: "Roselière", code: "ROS", help: "" },
      AUT: { label: "Autre (préciser dans les remarques)", code: "AUT", help: "" },
    },
    protection_method: {
      NON: { label: "Aucune protection", code: "NON", help: "Rien n'a été posé ni fait." },
      CGT: { label: "Cage-traîneau", code: "CGT", help: "Protection complémentaire : cage sur patins posée sur le nid, que l'on peut faire glisser avec le nid pour l'éloigner de la zone à moissonner." },
      CAG: { label: "Cage sans fond ou carré grillagé (avant moisson)", code: "CAG", help: "Grillage posé autour du nid avant la moisson ; la machine contourne le carré." },
      SA: { label: "Système anti-verse", code: "SA", help: "Protection complémentaire : dispositif qui maintient debout les tiges autour du nid pour qu'elles ne se couchent pas dessus." },
      DEG: { label: "Nid déplacé et grillagé", code: "DEG", help: "Le nid est déplacé de quelques mètres, puis entouré de grillage." },
      DEP: { label: "Nid déplacé", code: "DEP", help: "Le nid est déplacé de quelques mètres, hors du passage de la machine." },
      JAL: { label: "Jalons seuls", code: "JAL", help: "Piquets plantés près du nid pour le repérer, sans enclos." },
      BOT: { label: "Bottes de paille", code: "BOT", help: "Bottes de paille posées autour du nid." },
      CEL: { label: "Clôture électrique", code: "CEL", help: "Clôture électrifiée autour du nid, contre les prédateurs." },
      INJ: { label: "Poussins placés dans un autre nid", code: "INJ", help: "Les poussins ont été confiés à un autre nid, qui les élève (adoption)." },
      NTM: { label: "Nid trouvé pendant la moisson", code: "NTM", help: "Nid découvert au moment de la moisson, sans protection posée avant." },
      CDS: { label: "Poussins confiés à un centre de soins", code: "CDS", help: "Les poussins ont été emmenés dans un centre de soins pour la faune sauvage." },
      CANM: { label: "Carré non moissonné", code: "CANM", help: "L'agriculteur laisse une zone non moissonnée autour du nid." },
      AUT: { label: "Autre (préciser dans les remarques)", code: "AUT", help: "" },
    },
    laying_code: {
      OBS: { label: "Œufs vus et comptés", code: "", help: "Les œufs ont été comptés sur place." },
      DED: { label: "Nombre déduit (d'après les poussins, les coquilles…)", code: "", help: "Le nombre d'œufs est estimé sans les avoir vus." },
    },
    adult_identity: {
      ringed: { label: "Bague à la patte", code: "", help: "" },
      not_ringed: { label: "Pas de bague", code: "", help: "" },
      tagged_read: { label: "Marque alaire lue", code: "", help: "Le code des marques des ailes a pu être lu." },
      tagged_unread: { label: "Marque alaire vue, non lue", code: "", help: "Des marques sont visibles sur les ailes, mais le code n'a pas pu être lu." },
      not_tagged: { label: "Pas de marque alaire", code: "", help: "" },
      unknown: { label: "Je ne sais pas", code: "", help: "" },
    },
    date_precision: {
      exact: { label: "Date exacte", code: "", help: "" },
      before: { label: "Moisson avant cette date", code: "", help: "" },
      after: { label: "Moisson après cette date", code: "", help: "" },
    },
    breeding_index: {
      "0": { label: "Hors période de nidification", code: "0", help: "Observation en dehors de la saison de reproduction.", group: "none" },
      "1": { label: "Vu en période de nidification", code: "1", help: "Observation pendant la période de reproduction, dans un milieu favorable.", group: "possible" },
      "2": { label: "Parade ou défense du territoire", code: "2", help: "Comportement territorial : parade, poursuites, défense d'un secteur.", group: "probable" },
      "3": { label: "Cris d'alarme, oiseau agité", code: "3", help: "Cris d'alarme ou autre comportement agité suggérant la présence d'un nid.", group: "probable" },
      "4": { label: "Construction du nid", code: "4", help: "Transport de matériel (brindilles, herbes), construction du nid.", group: "probable" },
      "5": { label: "Passage de proie", code: "5", help: "Le mâle apporte une proie et la passe à la femelle, souvent en vol.", group: "certain" },
      "6": { label: "Adulte se posant sur un nid", code: "6", help: "Adulte gagnant un nid : il le rejoint et s'y pose.", group: "certain" },
      "7": { label: "Nid avec œufs", code: "7", help: "Nid avec œuf(s) : au moins un œuf vu.", group: "certain" },
      "8": { label: "Nid avec poussins", code: "8", help: "Nid avec poussin(s) : au moins un poussin vu.", group: "certain" },
      "9": { label: "Jeune volant", code: "9", help: "Jeune de l'année qui vole déjà (juvénile volant).", group: "certain" },
    },
  },
  terms: {
    cantonne: { term: "Couple cantonné", help: "Couple qui reste sur un même secteur pendant la saison de reproduction (parades, apports de proies, défense du territoire)." },
    jalon: { term: "Jalon, nid jalonné", help: "Piquet planté près du nid pour le retrouver dans la culture. Un nid jalonné est repéré, mais pas encore protégé par un enclos." },
    enclos: { term: "Enclos", help: "Grillage posé autour du nid pour le protéger de la moissonneuse et des prédateurs." },
    moisson: { term: "Moisson", help: "Récolte de la culture. Les jeunes busards ne volent souvent pas encore à cette date : c'est le principal danger pour les nids." },
    envol: { term: "Envol", help: "Les jeunes volent et quittent le nid." },
    baguage: { term: "Baguage", help: "Pose d'une bague numérotée à la patte d'un poussin, par un bagueur habilité. Le poids et l'aile pliée sont mesurés à cette occasion." },
    marque_alaire: { term: "Marque alaire", help: "Plaque colorée portant un code, fixée sur chaque aile. Elle permet de reconnaître un oiseau à distance." },
    drone: { term: "Survol au drone", help: "Le drone repère le nid d'en haut, sans piétiner la culture. Notez le nombre de survols." },
    insee: { term: "Code INSEE", help: "Code officiel à 5 caractères de la commune, utilisé par la base nationale. Il apparaît en petit sur la fiche, pour les experts." },
    table_cebc: { term: "Table d'âge (CEBC Chizé)", help: "Table de croissance du Centre d'études biologiques de Chizé : elle relie la longueur de l'aile pliée à l'âge du poussin." },
  },
} as const satisfies {
  breeding_groups: Record<string, GroupEntry>;
  fields: Record<string, FieldEntry>;
  lists: Record<string, Record<string, ListEntry>>;
  terms: Record<string, TermEntry>;
};
