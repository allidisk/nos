#pragma once
#include "sheet.h"
#include <KSyntaxHighlighting/SyntaxHighlighter>
#include <QObject>
#include <QPointer>
#include <QQuickTextDocument>
#include <QRectF>
#include <QTextDocument>
#include <QTimer>
#include <QVariant>
#include <memory>

class QFileSystemWatcher;

// One open text.
class Paper : public QObject {
    Q_OBJECT
    Q_PROPERTY(QQuickTextDocument *document READ document WRITE setDocument NOTIFY documentChanged)
    Q_PROPERTY(QString path READ path NOTIFY changed)
    Q_PROPERTY(QString name READ name NOTIFY changed)
    Q_PROPERTY(QString folder READ folder NOTIFY changed)
    Q_PROPERTY(bool modified READ modified NOTIFY changed)
    Q_PROPERTY(bool fixed READ fixed NOTIFY changed)             // may be read but not written
    Q_PROPERTY(bool odd READ odd NOTIFY changed)                 // holds something that would not survive editing
    Q_PROPERTY(bool blank READ blank NOTIFY changed)             // new and untouched
    Q_PROPERTY(QString details READ details NOTIFY changed)
    Q_PROPERTY(QString language READ language NOTIFY changed)
    Q_PROPERTY(bool code READ isCode NOTIFY changed)
    Q_PROPERTY(bool changedOutside READ changedOutside NOTIFY changed)
    Q_PROPERTY(QString indent READ indent NOTIFY changed)
    Q_PROPERTY(bool dark MEMBER m_dark WRITE setDark)
    Q_PROPERTY(int lineCount READ lineCount NOTIFY linesChanged)
public:
    explicit Paper(QObject *parent = nullptr);
    ~Paper() override;
    QQuickTextDocument *document() const { return m_quick; }
    void setDocument(QQuickTextDocument *d);
    QString path() const { return m_path; }
    QString name() const;
    QString folder() const;
    bool modified() const { return m_doc && m_doc->isModified(); }
    bool fixed() const { return m_fixed; }
    bool odd() const { return m_odd; }
    bool blank() const { return m_path.isEmpty() && m_doc && m_doc->isEmpty() && !modified(); }
    QString details() const;
    QString language() const;
    bool isCode() const;
    bool changedOutside() const { return m_outside; }
    QString indent() const { return m_indent; }
    void setDark(bool d);
    int lineCount() const { return m_doc ? m_doc->blockCount() : 1; }

    // These answer with what went wrong, or nothing.
    Q_INVOKABLE QString open(const QString &path);
    Q_INVOKABLE QString save();
    Q_INVOKABLE QString saveAs(const QString &path);
    Q_INVOKABLE QString reload();
    Q_INVOKABLE void keepMine();                                   // it changed on disk, never mind
    Q_INVOKABLE void recover(const QString &draft);
    Q_INVOKABLE void forget();                                     // the changes are not wanted

    Q_INVOKABLE QVariantList numbers(qreal top, qreal height) const;   // n, y, height of the lines in view
    Q_INVOKABLE int lineOf(int at) const;
    Q_INVOKABLE int columnOf(int at) const;
    Q_INVOKABLE int lineStart(int line) const;
    Q_INVOKABLE QString leading(int at) const;                     // the spaces this line begins with, up to here
    Q_INVOKABLE QVariantMap find(const QString &what, int from, bool back, bool exact, bool words) const;
    Q_INVOKABLE int replaceAll(const QString &what, const QString &with, bool exact, bool words);
    Q_INVOKABLE void replace(int from, int to, const QString &with);
    Q_INVOKABLE QVariantMap shift(int from, int to, bool out);     // moves whole lines in or out
    Q_INVOKABLE int wordCount() const;
    Q_INVOKABLE void setLanguage(const QString &name);
    Q_INVOKABLE QStringList languages() const;
Q_SIGNALS:
    void documentChanged();
    void changed();
    void linesChanged();
    void shortened();        // too long, only the beginning is here
    void converted();        // saved as UTF-8 because it had to be
private:
    QString raw() const;
    void fill(const QString &text);
    void dress();
    void watch();
    void draft();
    QString put(const QString &path);
    QList<QPair<int, int>> all(const QString &text, const QString &what, bool exact, bool words) const;
    QPointer<QQuickTextDocument> m_quick;
    QPointer<QTextDocument> m_doc;
    std::unique_ptr<KSyntaxHighlighting::SyntaxHighlighter> m_paint;
    QString m_path, m_indent = QStringLiteral("    "), m_untitled, m_draft, m_stamp, m_chosen;
    sheet::Code m_code = sheet::Code::Utf8;
    sheet::Ends m_ends = sheet::Ends::Unix;
    bool m_fixed = false, m_odd = false, m_outside = false, m_dark = false, m_mixed = false, m_filling = false;
    QTimer m_draftSoon, m_lookSoon;
    QFileSystemWatcher *m_watch = nullptr;
};
