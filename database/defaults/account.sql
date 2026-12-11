CREATE TABLE accounts (id INTEGER PRIMARY KEY, enabled INTEGER NOT NULL DEFAULT 1, serial TEXT UNIQUE, password TEXT);
CREATE TABLE phone_scores (account_id INTEGER NOT NULL, game TEXT NOT NULL, score INTEGER NOT NULL, PRIMARY KEY (game, account_id));
CREATE INDEX phone_score_ranking ON phone_scores(game, score DESC, account_id);
