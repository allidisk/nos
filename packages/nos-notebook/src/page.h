#pragma once
#include <QObject>
#include <QPointer>
#include <QQuickTextDocument>
#include <QTextCharFormat>
#include <QTextCursor>
#include <functional>
#include <QTimer>
#include <QVariant>

// The note being written, and the folder all notes live in (Documents/Notebook, one Markdown file each,
// so they open anywhere). Formatting buttons act on the selection, or on the word or line the cursor is in.
class Page : public QObject {
    Q_OBJECT
    Q_PROPERTY(QQuickTextDocument *document READ document WRITE setDocument NOTIFY documentChanged)
    Q_PROPERTY(int cursor MEMBER m_cursor NOTIFY cursorMoved)
    Q_PROPERTY(int selectionStart MEMBER m_selStart NOTIFY cursorMoved)
    Q_PROPERTY(int selectionEnd MEMBER m_selEnd NOTIFY cursorMoved)
    Q_PROPERTY(QString path READ path NOTIFY pathChanged)
    Q_PROPERTY(bool bold READ bold NOTIFY formatChanged)
    Q_PROPERTY(bool italic READ italic NOTIFY formatChanged)
    Q_PROPERTY(bool strike READ strike NOTIFY formatChanged)
    Q_PROPERTY(int heading READ heading NOTIFY formatChanged)
    Q_PROPERTY(int list READ list NOTIFY formatChanged)       // 0 none, 1 bullets, 2 numbers, 3 checklist
    Q_PROPERTY(QVariantList notes READ notes NOTIFY notesChanged)
    Q_PROPERTY(QString search READ search WRITE setSearch NOTIFY notesChanged)
public:
    explicit Page(QObject *parent = nullptr);
    ~Page() override { save(); }
    QQuickTextDocument *document() const { return m_doc; }
    void setDocument(QQuickTextDocument *d);
    QString path() const { return m_path; }
    bool bold() const;
    bool italic() const;
    bool strike() const;
    int heading() const;
    int list() const;
    QVariantList notes() const;
    QString search() const { return m_search; }
    void setSearch(const QString &s) { if (s == m_search) return; m_search = s; Q_EMIT notesChanged(); }

    Q_INVOKABLE void open(const QString &path);
    Q_INVOKABLE void fresh();
    Q_INVOKABLE void save();
    Q_INVOKABLE void remove();                     // to the trash, where it can be fetched back
    Q_INVOKABLE bool toggleBold();     // with nothing selected and no word here, the next letters typed get it
    Q_INVOKABLE bool toggleItalic();
    Q_INVOKABLE bool toggleStrike();
    Q_INVOKABLE void setHeading(int level);        // 0 is ordinary text
    Q_INVOKABLE void setList(int kind);            // same numbers as list; the current kind again turns it off
    Q_INVOKABLE bool tapped(int pos, bool beforeText);  // ticks a checklist box
    Q_INVOKABLE QString folder() const;

Q_SIGNALS:
    void documentChanged();
    void cursorMoved();
    void pathChanged();
    void formatChanged();
    void notesChanged();
    void loaded();

private:
    bool apply(const std::function<void(QTextCharFormat &)> &change);
    QTextCursor here(bool word) const;
    QString titleOf(const QString &text) const;
    void scan();
    void setPath(const QString &p);
    QPointer<QQuickTextDocument> m_doc;
    int m_cursor = 0, m_selStart = 0, m_selEnd = 0;
    QTextCharFormat m_pending;  // the look the next letters get
    int m_pendingAt = -1;       // where they have to be typed for that
    bool m_styling = false;
    QTextCharFormat look() const;
    QString m_path, m_search;
    bool m_loading = false, m_dirty = false;
    QTimer m_later;
    struct Note { QString path, title, text; qint64 when; };
    QList<Note> m_all;
};
