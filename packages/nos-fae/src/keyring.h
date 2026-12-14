#pragma once
#include <QString>
#include <functional>

// The API key in the system keyring. Every call returns at once and answers later, because the keyring may
// have to ask for a password first.
namespace Keyring {
void load(std::function<void(bool ok, QString key)> done);       // ok with no key: the keyring works but is empty
void save(const QString &key, std::function<void(bool ok)> done);
void forget(std::function<void(bool ok)> done);
}
