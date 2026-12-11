CREATE TABLE user_vehicle (id INTEGER PRIMARY KEY AUTOINCREMENT, owner TEXT NOT NULL, data TEXT NOT NULL);
CREATE INDEX user_vehicle_owner ON user_vehicle(owner);
