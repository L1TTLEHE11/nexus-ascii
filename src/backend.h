#pragma once
#include <QObject>
#include <QProcess>
#include <QJsonObject>
#include <QJsonArray>
#include <QMap>
#include <functional>

using Obj = QJsonObject;
using Arr = QJsonArray;
class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QJsonObject state READ state NOTIFY changed)
public:
    explicit Backend(QObject *parent=nullptr);
    ~Backend();
    Obj state() const {return s;}
    Q_INVOKABLE void connectServer();
    Q_INVOKABLE void send(QString message, int route, QString model, QString effort);
    Q_INVOKABLE void stop();
    Q_INVOKABLE void decide(bool allow);
    Q_INVOKABLE void fresh();
    Q_INVOKABLE void history();
    Q_INVOKABLE void resume(QString id);
    Q_INVOKABLE void folder(QString path);
    Q_INVOKABLE void access(bool write);
    void receive(Obj msg);
    static QString task(QString input, int route, QString helper);
signals:
    void changed();
    void accepted();
    void sent(Obj packet);
private:
    friend class NexusAsciiTests;
    Obj s;
    QProcess server;
    QMap<int,std::function<void(Obj)>> callbacks;
    int serial=0;
    QString root, turn,helper;
    Arr approvals;
    void write(Obj data);
    void rpc(QString name,Obj params,std::function<void(Obj)> callback={});
    void error(QString text);
    void agent(QString id,Obj fields);
    void log(QString text,QString id={});
    void post(QString name,QString text,QString id={});
    void event(QString method,Obj params);
    Obj options() const;
};
