import 'dart:ui';

const species = <String>[
  'pygargus',
  'cyaneus',
  'aeruginosus',
  'macrourus',
  'maillardi',
  'unknown',
];

const speciesAbbr = <String, String>{
  'pygargus': 'BC',
  'cyaneus': 'BSM',
  'aeruginosus': 'BDR',
  'macrourus': 'BP',
  'maillardi': 'BM',
  'unknown': 'B?',
};

const speciesNationalCode = <String, String>{
  'pygargus': 'CP',
  'cyaneus': 'CC',
  'aeruginosus': 'CA',
  'macrourus': 'CM',
  'maillardi': 'CI',
};

const speciesColors = <String, Color>{
  'pygargus': Color(0xFF1F77B4),
  'cyaneus': Color(0xFF2CA02C),
  'aeruginosus': Color(0xFFD62728),
  'macrourus': Color(0xFF9467BD),
  'maillardi': Color(0xFF8C564B),
  'unknown': Color(0xFF7F7F7F),
};

const sexes = <String>[
  'male',
  'female',
  'pair',
  'immature',
  'female_type',
  'unknown',
];

const breedingIndices = <int>[0, 1, 2, 3, 4, 5, 6, 7, 8, 9];

const tagStatuses = <String>['no', 'unread', 'read', 'undefined'];

const sensitiveBreedingIndex = 3;

const nestStatuses = <String>[
  'suspected',
  'located',
  'marked',
  'protected',
  'fledged',
  'fledged_cleared',
  'failed_protected',
  'failed',
];

const sheetTypes = <String>['NID', 'CPL'];

const nestTypes = <String>[
  'birth',
  'host',
  'care_center',
  'hack',
  'release_site',
];

const habitats = <String>[
  'AVO',
  'BAB',
  'BLE',
  'BLB',
  'CIV',
  'COL',
  'CF',
  'DAC',
  'FET',
  'FRI',
  'PRA',
  'JAC',
  'LAH',
  'LAS',
  'LUZ',
  'MAR',
  'ORP',
  'ORH',
  'PIN',
  'POI',
  'RAY',
  'FEU',
  'RON',
  'ROS',
  'AUT',
];

const protectionMethods = <String>[
  'NON',
  'CGT',
  'CAG',
  'SA',
  'DEG',
  'DEP',
  'JAL',
  'BOT',
  'CEL',
  'INJ',
  'NTM',
  'CDS',
  'CANM',
  'AUT',
];

const adultIdentities = <String>[
  'ringed',
  'not_ringed',
  'tagged_read',
  'tagged_unread',
  'not_tagged',
  'unknown',
];

const chickSexes = <String>[
  '?',
  'female',
  'female_probable',
  'male',
  'male_probable',
];

const farmerAgreements = <String>['yes', 'no', 'pending'];

const datePrecisions = <String>['exact', 'before', 'after'];

const layingCodes = <String>['OBS', 'DED'];

const nestStatusTransitions = <String, List<String>>{
  'suspected': ['located', 'failed'],
  'located': ['marked', 'protected', 'fledged', 'failed'],
  'marked': ['protected', 'fledged', 'failed'],
  'protected': ['fledged', 'failed_protected'],
  'fledged': ['fledged_cleared'],
  'failed_protected': ['failed'],
  'fledged_cleared': <String>[],
  'failed': <String>[],
};

const nestNextAction = <String, String>{
  'suspected': 'drone',
  'located': 'stakes',
  'marked': 'enclosure',
  'protected': 'monitor',
  'fledged': 'remove_enclosure',
  'fledged_cleared': 'export_ready',
  'failed_protected': 'remove_enclosure',
  'failed': 'export_ready',
};

const wingAgeTable = <int, ({int pygargus, int cyaneus, int aeruginosus})>{
  8: (pygargus: 42, cyaneus: 47, aeruginosus: 45),
  9: (pygargus: 51, cyaneus: 55, aeruginosus: 52),
  10: (pygargus: 61, cyaneus: 64, aeruginosus: 57),
  11: (pygargus: 70, cyaneus: 73, aeruginosus: 65),
  12: (pygargus: 80, cyaneus: 81, aeruginosus: 72),
  13: (pygargus: 89, cyaneus: 90, aeruginosus: 80),
  14: (pygargus: 98, cyaneus: 98, aeruginosus: 89),
  15: (pygargus: 108, cyaneus: 107, aeruginosus: 98),
  16: (pygargus: 117, cyaneus: 116, aeruginosus: 108),
  17: (pygargus: 127, cyaneus: 124, aeruginosus: 119),
  18: (pygargus: 136, cyaneus: 133, aeruginosus: 129),
  19: (pygargus: 145, cyaneus: 142, aeruginosus: 140),
  20: (pygargus: 155, cyaneus: 150, aeruginosus: 151),
  21: (pygargus: 164, cyaneus: 159, aeruginosus: 163),
  22: (pygargus: 174, cyaneus: 167, aeruginosus: 174),
  23: (pygargus: 183, cyaneus: 176, aeruginosus: 182),
  24: (pygargus: 192, cyaneus: 185, aeruginosus: 195),
  25: (pygargus: 202, cyaneus: 193, aeruginosus: 206),
  26: (pygargus: 211, cyaneus: 202, aeruginosus: 212),
  27: (pygargus: 221, cyaneus: 211, aeruginosus: 225),
  28: (pygargus: 230, cyaneus: 219, aeruginosus: 227),
  29: (pygargus: 239, cyaneus: 228, aeruginosus: 238),
  30: (pygargus: 248, cyaneus: 236, aeruginosus: 248),
  31: (pygargus: 257, cyaneus: 244, aeruginosus: 257),
  32: (pygargus: 266, cyaneus: 252, aeruginosus: 266),
};
