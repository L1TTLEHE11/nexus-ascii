#include "backend.h"
#include <QDir>
#include <QJsonDocument>
#include <QDateTime>
#include <QTimer>

Backend::Backend(QObject *p):QObject(p) {
    s={{"cwd",QDir::currentPath()},{"ready",false},{"write",false},{"busy",false},
       {"models",Arr{}},{"recent",Arr{}},{"prompt",QString()}};
    fresh();
    connect(&server,&QProcess::readyReadStandardOutput,this,[this] {
        while(server.canReadLine()){
            auto doc=QJsonDocument::fromJson(server.readLine());
            if(doc.isObject()) receive(doc.object());
        }
    });
    server.setStandardErrorFile(QProcess::nullDevice());
    connect(&server,&QProcess::errorOccurred,this,[this](auto){error(server.errorString());});
    connect(&server,&QProcess::finished,this,[this] {
        callbacks.clear(); approvals={};s["prompt"]="";s["ready"]=false;turn.clear();
        error("Codex отключён. Подключитесь повторно.");
    });
}
Backend::~Backend(){
    server.disconnect(this);
    if(server.state()!=QProcess::NotRunning){
        server.closeWriteChannel();
        if(!server.waitForFinished(600)){server.terminate();if(!server.waitForFinished(350)) server.kill();}
    }
}
void Backend::write(Obj data){
    emit sent(data);
    if(server.state()!=QProcess::NotRunning)
        server.write(QJsonDocument(data).toJson(QJsonDocument::Compact)+"\n");
}
void Backend::rpc(QString name, Obj params,std::function<void(Obj)> callback){
    callbacks[++serial]=callback;
    write({{"id",serial},{"method",name},{"params",params}});
}
void Backend::connectServer(){
    if(server.state()!=QProcess::NotRunning) return;
    s["error"]="";s["ready"]=false;emit changed();
    server.start("codex",{"app-server","--listen","stdio://"});
    rpc("initialize",{{"clientInfo",Obj{{"name","nexus"},{"version","0.1.0"}}}},[this](Obj){
        write({{"method","initialized"}});
        rpc("model/list",{},[this](Obj result){
            Arr models;
            for(auto v:result["data"].toArray()){
                auto m=v.toObject();if(m["hidden"].toBool())continue;
                auto name=m["model"].toString();
                if(name=="gpt-6.2-sol")helper=name;
                Arr levels;
                for(auto e:m["supportedReasoningEfforts"].toArray())levels.append(e.toObject()["reasoningEffort"]);
                models.append(Obj{{"name",name},{"levels",levels}});
            }
            if(models.isEmpty()){error("Нет доступных моделей. Проверьте вход в Codex.");return;}
            s["models"]=models;s["ready"]=true;s["helper"]=helper;emit changed();history();
        });
    });
}
void Backend::error(QString text){
    s["error"]=text;s["busy"]=false;emit changed();
}
void Backend::fresh(){
    if(s["busy"].toBool())return;
    root.clear();turn.clear();
    for(auto key:{"messages","agents","events"})s[key]=Arr{};
    s["error"]="";s["tokens"]=Obj{};s["thread"]="";s["route"]=0;
    emit changed();
}
void Backend::folder(QString path){
    if(s["busy"].toBool())return;
    if(path.startsWith("~/"))path=QDir::homePath()+path.mid(1);
    QDir dir(path);
    if(path.isEmpty()||!dir.exists()){error("Папка не найдена");return;}
    s["cwd"]=dir.canonicalPath();s["write"]=false;s["recent"]=Arr{};fresh();history();
}
void Backend::access(bool enabled){
    if(!root.isEmpty()||s["busy"].toBool())return;
    s["write"]=enabled;emit changed();
}
Obj Backend::options() const{
    return {{"cwd",s["cwd"]},{"sandbox",s["write"].toBool()?"workspace-write":"read-only"},
            {"approvalPolicy","on-request"}};
}
void Backend::history(){
    if(!s["ready"].toBool())return;
    auto cwd=s["cwd"].toString();
    rpc("thread/list",{{"limit",30},{"cwd",cwd},{"archived",false}},[this,cwd](Obj data){
        if(s["cwd"]!=cwd)return;
        Arr rows;
        for(auto v:data["data"].toArray()){
            auto t=v.toObject();
            if(t["parentThreadId"].isString()||t["cwd"]!=cwd)continue;
            rows.append(Obj{{"id",t["id"]},{"name",t["name"].toString(t["preview"].toString()).left(100)}});
        }
        s["recent"]=rows;emit changed();
    });
}
void Backend::resume(QString id){
    if(s["busy"].toBool()||!s["ready"].toBool()||id.isEmpty())return;
    fresh();s["busy"]=true;emit changed();auto o=options();o["threadId"]=id;
    rpc("thread/resume",o,[this](Obj result){
        Obj t=result["thread"].toObject();root=t["id"].toString();s["thread"]=root;
        for(auto v:t["turns"].toArray()){
            for(auto item:v.toObject()["items"].toArray()){
                Obj a=item.toObject();
                if(a["type"]=="userMessage"){
                    QString txt;
                    for(auto b:a["content"].toArray())txt+=b.toObject()["text"].toString();
                    post("ВЫ",txt.section("\n\n[NEXUS]",0,0));
                }else if(a["type"]=="agentMessage")post("MAIN",a["text"].toString());
            }
        }
        s["busy"]=false;emit changed();
    });
}
QString Backend::task(QString input,int route,QString helper){
    if(route==0)return input;
    const QString roles=route==1?"одного субагента CHECK для независимой проверки":"двух субагентов параллельно: SCOUT собирает факты, CHECK проверяет риски";
    return input+"\n\n[NEXUS] Для этого запроса запусти "+roles+
        ". Только чтение для помощников, без вложенных делегаций. Дай каждому узкий контекст и лимит ответа 100 слов. "+
        (helper.isEmpty()?QString():"Модель помощников "+helper+", low. ")+"Дождись результатов и дай единый краткий ответ.";
}
void Backend::send(QString text,int route,QString model,QString effort){
    text=text.trimmed();
    if(text.isEmpty()||s["busy"].toBool()||!s["ready"].toBool())return;
    s["busy"]=true;s["error"]="";s["route"]=route;emit changed();
    auto run=[this,text,route,model,effort](Obj result){
        if(root.isEmpty())root=result["thread"].toObject()["id"].toString();
        if(root.isEmpty()){error("Нет идентификатора диалога");return;}
        s["thread"]=root;agent(root,{{"name","MAIN"},{"model",model},{"status","запуск"},{"action",""}});
        Obj p{{"threadId",root},{"model",model},{"input",Arr{Obj{{"type","text"},{"text",task(text,route,helper)}}}}};
        if(!effort.isEmpty())p["effort"]=effort;
        rpc("turn/start",p,[this,text](Obj r){
            turn=r["turn"].toObject()["id"].toString();
            post("ВЫ",text);emit accepted();emit changed();
        });
    };
    if(root.isEmpty()){
        Obj opts=options();opts["model"]=model;
        rpc("thread/start",opts,run);
    }else run({});
}
void Backend::stop(){
    if(!turn.isEmpty())rpc("turn/interrupt",{{"threadId",root},{"turnId",turn}});
}
void Backend::agent(QString id,Obj fields){
    if(id.isEmpty())return;
    Arr a=s["agents"].toArray();int i=0;
    while(i<a.size()&&a[i].toObject()["id"]!=id)++i;
    Obj node=i<a.size()?a[i].toObject():Obj{{"id",id},{"name",id==root?"MAIN":id.left(7)}};
    for(auto k:fields.keys())if(!fields[k].toVariant().toString().isEmpty())node[k]=fields[k];
    if(i==a.size())a.append(node);else a[i]=node;
    s["agents"]=a;
}
void Backend::log(QString text,QString id){
    Arr a=s["events"].toArray();
    a.prepend(Obj{{"time",QTime::currentTime().toString("HH:mm:ss")},{"text",text},{"id",id}});
    if(a.size()>150)a.removeLast();
    s["events"]=a;
}
void Backend::post(QString name,QString text,QString id){
    Arr a=s["messages"].toArray();
    if(!id.isEmpty())for(int i=a.size()-1;i>=0;--i){
        if(a[i].toObject()["id"]==id){a[i]=Obj{{"id",id},{"name",name},{"text",text}};s["messages"]=a;return;}
    }
    a.append(Obj{{"id",id},{"name",name},{"text",text}});s["messages"]=a;
}
void Backend::decide(bool allow){
    if(approvals.isEmpty())return;
    auto q=approvals.takeAt(0).toObject();
    write({{"id",q["id"]},{"result",Obj{{"decision",allow?"accept":"decline"}}}});
    s["prompt"]=approvals.isEmpty()?QString():approvals.first().toObject()["label"].toString();emit changed();
}
void Backend::receive(Obj msg){
    auto method=msg["method"].toString();Obj params=msg["params"].toObject();
    if(method.isEmpty()){
        auto cb=callbacks.take(msg["id"].toInt());
        if(msg.contains("error")){
            auto reason=msg["error"].toObject()["message"].toString();
            if(!turn.isEmpty()){s["error"]=reason;emit changed();}else error(reason);
        }else if(cb)cb(msg["result"].toObject());
    }else if(msg.contains("id")){
        if(method=="item/commandExecution/requestApproval"||method=="item/fileChange/requestApproval"){
            QString label=params["threadId"].toString().left(8)+" · "+method+"\n"+params["cwd"].toString()+"\n"+
                params["command"].toString(params["grantRoot"].toString())+"\n"+params["reason"].toString();
            approvals.append(Obj{{"id",msg["id"]},{"label",label}});
            s["prompt"]=approvals.first().toObject()["label"];emit changed();
        }else{
            write({{"id",msg["id"]},{"error",Obj{{"code",-32601},{"message","Unsupported request"}}}});
            s["error"]="Отклонён неподдерживаемый запрос: "+method;emit changed();
        }
    }else event(method,params);
}
void Backend::event(QString m,Obj p){
    if(root.isEmpty())return;
    auto id=p["threadId"].toString();
    auto known=[this](QString key){
        if(key==root)return true;
        for(auto a:s["agents"].toArray())if(a.toObject()["id"]==key)return true;
        return false;
    };
    if(m=="thread/started"){
        Obj t=p["thread"].toObject();
        if(!known(t["parentThreadId"].toString()))return;
        agent(t["id"].toString(),{{"name",t["agentNickname"]},{"model",t["model"]},{"parent",t["parentThreadId"]},{"status","запуск"}});
        emit changed();return;
    }
    if(!known(id))return;
    bool main=id==root;
    auto who=main?QString("MAIN"):id.left(7);
    if(m=="thread/tokenUsage/updated"){
        Obj u=p["tokenUsage"].toObject()["total"].toObject();
        if(main)s["tokens"]=u;
        agent(id,{{"tokens",u["totalTokens"]}});
    }else if(m=="turn/started"){
        if(main){turn=p["turn"].toObject()["id"].toString();s["busy"]=true;}
        agent(id,{{"status","в работе"}});log(who+" → старт",id);
    }else if(m=="turn/completed"){
        Obj t=p["turn"].toObject();
        QString status=t["status"]=="completed"?"готово":t["status"]=="interrupted"?"остановлен":"ошибка";
        agent(id,{{"status",status},{"action","—"}});log(who+" · "+status,id);
        if(main){
            s["busy"]=false;turn.clear();approvals={};s["prompt"]="";
            if(t["error"].isObject())s["error"]=t["error"].toObject()["message"];
            history();
        }
    }else if(m=="item/agentMessage/delta"&&main){
        QString key=p["itemId"].toString();
        auto a=s["messages"].toArray();
        QString old=(!a.isEmpty()&&a.last().toObject()["id"]==key)?a.last().toObject()["text"].toString():QString();
        post("MAIN",old+p["delta"].toString(),key);
    }else if(m=="item/started"||m=="item/completed"){
        Obj item=p["item"].toObject();QString type=item["type"].toString();
        bool done=m=="item/completed";
        if(type=="agentMessage"){
            if(done&&main)post("MAIN",item["text"].toString(),item["id"].toString());
            if(done&&!main)agent(id,{{"result",item["text"]}});
            if(!done)agent(id,{{"action","пишет ответ"}});
        }else if(type=="collabAgentToolCall"||type=="collabToolCall"){
            Obj states=item["agentsStates"].toObject();
            auto targets=item["receiverThreadIds"].toArray();
            for(auto key:states.keys())if(!targets.contains(key))targets.append(key);
            for(auto target:targets){
                QString key=target.toString();Obj st=states[key].toObject();
                QString status=st["status"].toString();
                if(status.isEmpty()&&item["tool"]=="spawnAgent")status="запуск";
                agent(key,{{"parent",id},{"status",status},{"task",item["prompt"]},{"model",item["model"]},{"result",st["message"]}});
                if(done)log(who+" → "+key.left(7)+" · "+item["tool"].toString(),key);
            }
            agent(id,{{"action",done?"анализ":item["tool"].toString()}});
        }else if(type=="commandExecution"||type=="fileChange"||type=="webSearch"||type=="mcpToolCall"||type=="contextCompaction"){
            QString action=type+" "+item["tool"].toString();
            if(type=="commandExecution")action="команда";
            if(type=="fileChange")action="правка файлов";
            if(type=="webSearch")action="поиск";
            agent(id,{{"action",done?"анализ":action}});
            log(who+(done?" ← ":" → ")+action+" "+item["status"].toString(),id);
        }else return;
    }else if(m=="error"){
        s["error"]=p["error"].toObject()["message"];
    }else return;
    emit changed();
}
