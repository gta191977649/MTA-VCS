CREATE TABLE properties (owner TEXT, house TEXT, PRIMARY KEY (owner, house));
CREATE TABLE profiles (owner TEXT PRIMARY KEY, selected TEXT);
CREATE TABLE radio_settings (owner TEXT, house TEXT, station INTEGER NOT NULL, PRIMARY KEY (owner, house));
