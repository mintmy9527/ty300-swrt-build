<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">
<html xmlns="http://www.w3.org/1999/xhtml">
<head>
<meta http-equiv="X-UA-Compatible" content="IE=Edge"/>
<meta http-equiv="Content-Type" content="text/html; charset=utf-8" />
<meta HTTP-EQUIV="Pragma" CONTENT="no-cache">
<meta HTTP-EQUIV="Expires" CONTENT="-1">
<title>SCTY TY-300 - Clash (mihomo) Transparent Proxy</title>
<link rel="stylesheet" type="text/css" href="index_style.css">
<link rel="stylesheet" type="text/css" href="form_style.css">
<script type="text/javascript" src="/js/jquery.js"></script>
<script type="text/javascript" src="/state.js"></script>
<script type="text/javascript" src="/general.js"></script>
<script type="text/javascript" src="/popup.js"></script>
<script>
var db_clash = {};
function init() {
  show_menu();
  var host = window.location.hostname || "192.168.50.1";
  document.getElementById("ui_link").href = "http://" + host + ":9090/ui";
  document.getElementById("ui_url_text").innerText = "http://" + host + ":9090/ui";
  get_dbus_data();
}
function get_dbus_data() {
  $.ajax({
    type: "GET",
    url: "/_api/clash_",
    dataType: "json",
    success: function(data) {
      db_clash = (data && data.result && data.result[0]) ? data.result[0] : {};
      document.getElementById("clash_enable").checked = (db_clash["clash_enable"] == "1");
      if (db_clash["clash_mode"]) document.getElementById("clash_mode").value = db_clash["clash_mode"];
      if (db_clash["clash_sub_url"]) document.getElementById("clash_sub_url").value = db_clash["clash_sub_url"];
    }
  });
}
function submit_clash(action) {
  var id = parseInt(Math.random() * 100000000);
  var payload = {
    "id": id,
    "method": "clash_config.sh",
    "params": [action || "apply"],
    "fields": {
      "clash_enable": document.getElementById("clash_enable").checked ? "1" : "0",
      "clash_mode": document.getElementById("clash_mode").value,
      "clash_sub_url": document.getElementById("clash_sub_url").value
    }
  };
  document.getElementById("status_msg").innerText = (action === "update") ? "Updating subscription & restarting Clash..." : "Applying Clash settings...";
  $.ajax({
    url: "/_api/",
    type: "POST",
    dataType: "json",
    data: JSON.stringify(payload),
    success: function() {
      document.getElementById("status_msg").innerText = "Done! Open MetaCubeXD Dashboard to verify proxies.";
    },
    error: function() {
      document.getElementById("status_msg").innerText = "Request sent. Check /tmp/clash.log via SSH if Softcenter API is initializing.";
    }
  });
}
</script>
</head>
<body onload="init();">
<div id="TopBanner"></div>
<div id="Loading" class="popup_bg"></div>
<table class="content" align="center" cellpadding="0" cellspacing="0">
  <tr>
    <td width="17">&nbsp;</td>
    <td valign="top" width="202"><div id="mainMenu"></div><div id="subMenu"></div></td>
    <td valign="top">
      <div id="tabMenu" class="submenuBlock"></div>
      <table width="98%" border="0" align="left" cellpadding="0" cellspacing="0">
        <tr>
          <td align="left" valign="top">
            <table width="760px" border="0" cellpadding="5" cellspacing="0" bordercolor="#6b8fa3" class="FormTitle" id="FormTitle">
              <tr>
                <td bgcolor="#4D595D" colspan="3" valign="top">
                  <div class="formfonttitle">Clash (mihomo) 透明代理 &amp; MetaCubeXD 控制台</div>
                  <div style="margin:10px 0 10px 5px;" class="splitLine"></div>
                  <div class="formfontdesc">
                    内置 mihomo 核心 + MetaCubeXD Web UI，支持内核级 <b>TPROXY + Socket Match</b> (TCP/UDP) 与 <b>TUN</b> 模式。<br/>
                    配置文件路径：<code>/jffs/clash/config.yaml</code> | 日志：<code>/tmp/clash.log</code>
                  </div>
                  <table width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable">
                    <thead><tr><td colspan="2">基本设置</td></tr></thead>
                    <tr>
                      <th width="30%">启用 Clash (mihomo)</th>
                      <td><input type="checkbox" id="clash_enable" /> <label for="clash_enable">开机自启并运行透明代理</label></td>
                    </tr>
                    <tr>
                      <th>透明代理模式</th>
                      <td>
                        <select id="clash_mode" class="input_option">
                          <option value="tproxy">TPROXY + Socket Match (推荐，TCP+UDP)</option>
                          <option value="tun">TUN 模式 (使用 /dev/net/tun)</option>
                          <option value="mixed">仅本地混合代理端口 (7890)</option>
                        </select>
                      </td>
                    </tr>
                    <tr>
                      <th>订阅链接 (YAML)</th>
                      <td>
                        <input type="text" id="clash_sub_url" class="input_ss_table" style="width:95%;" placeholder="https://example.com/clash.yaml" />
                      </td>
                    </tr>
                    <tr>
                      <th>MetaCubeXD 面板</th>
                      <td>
                        <a id="ui_link" href="#" target="_blank" class="button_gen" style="display:inline-block;padding:4px 12px;text-decoration:none;">打开 MetaCubeXD 控制台</a>
                        <span id="ui_url_text" style="margin-left:10px;color:#FC0;"></span>
                      </td>
                    </tr>
                  </table>
                  <div style="margin:12px 0;color:#FC0;" id="status_msg"></div>
                  <div class="apply_gen">
                    <input class="button_gen" type="button" value="保存并应用" onclick="submit_clash('apply');" />
                    <input class="button_gen" type="button" value="更新订阅并重启" onclick="submit_clash('update');" />
                  </div>
                </td>
              </tr>
            </table>
          </td>
        </tr>
      </table>
    </td>
  </tr>
</table>
<div id="footer"></div>
</body>
</html>
