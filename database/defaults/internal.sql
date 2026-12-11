-- Native MTA accounts. No users, passwords, serials, or saved account data.
CREATE TABLE accounts (id INTEGER PRIMARY KEY, name TEXT, password TEXT, ip TEXT, serial TEXT, httppass TEXT);
CREATE TABLE userdata (id INTEGER PRIMARY KEY, userid INTEGER, key TEXT, value TEXT, type INTEGER);
CREATE TABLE serialusage (id INTEGER PRIMARY KEY, userid INTEGER, serial TEXT, added_ip TEXT, added_date INTEGER, auth_who INTEGER, auth_date INTEGER, last_login_ip TEXT, last_login_date INTEGER, last_login_http_date INTEGER);
CREATE INDEX IDX_SERIALUSAGE_USERID ON serialusage(userid);
CREATE UNIQUE INDEX IDX_SERIALUSAGE_USERID_SERIAL_U ON serialusage(userid, serial);
CREATE UNIQUE INDEX IDX_ACCOUNTS_NAME_U ON accounts(name);
CREATE UNIQUE INDEX IDX_USERDATA_USERID_KEY_U ON userdata(userid, key);
