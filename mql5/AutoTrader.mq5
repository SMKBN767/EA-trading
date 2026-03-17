//+------------------------------------------------------------------+
//|                                                  AutoTrader.mq5  |
//|                        MT5 Expert Advisor - Auto Trading System  |
//|  Strategy : EMA Crossover + RSI Filter + ATR-based SL/TP        |
//|  Bridge   : Sends trade events to Next.js dashboard via HTTP     |
//+------------------------------------------------------------------+
#property copyright "AutoTrader EA"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Indicators\Trend.mqh>

//--- Input Parameters
input group "=== Strategy Settings ==="
input int      EMA_Fast          = 9;           // Fast EMA period
input int      EMA_Slow          = 21;          // Slow EMA period
input int      RSI_Period        = 14;          // RSI period
input double   RSI_Overbought    = 70.0;        // RSI overbought level
input double   RSI_Oversold      = 30.0;        // RSI oversold level

input group "=== Risk Management ==="
input double   RiskPercent       = 1.0;         // Risk per trade (% of balance)
input double   ATR_Multiplier_SL = 1.5;         // ATR multiplier for Stop Loss
input double   ATR_Multiplier_TP = 3.0;         // ATR multiplier for Take Profit
input int      ATR_Period        = 14;          // ATR period
input int      MaxOpenPositions  = 3;           // Maximum simultaneous positions
input double   MaxDailyLossPct   = 3.0;         // Max daily loss (% of balance)

input group "=== Trading Hours ==="
input int      TradingStartHour  = 7;           // Trading start hour (server time)
input int      TradingEndHour    = 20;          // Trading end hour (server time)

input group "=== Dashboard Bridge ==="
input string   DashboardURL      = "http://localhost:3000"; // Next.js dashboard URL
input bool     EnableBridge      = true;        // Send data to dashboard
input string   EA_Magic_Comment  = "AutoTrader_EA"; // Trade comment / identifier

input group "=== EA Settings ==="
input ulong    MagicNumber       = 20240101;    // EA Magic Number
input bool     EnableBuyTrades   = true;        // Allow BUY trades
input bool     EnableSellTrades  = true;        // Allow SELL trades

//--- Global Variables
CTrade         trade;
CPositionInfo  positionInfo;

int            emaFastHandle;
int            emaSlowHandle;
int            rsiHandle;
int            atrHandle;

double         emaFastBuffer[];
double         emaSlowBuffer[];
double         rsiBuffer[];
double         atrBuffer[];

datetime       lastBarTime       = 0;
double         dailyStartBalance = 0;
datetime       dailyResetTime    = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Set magic number
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(10);
   trade.SetTypeFilling(ORDER_FILLING_IOC);

   //--- Create indicator handles
   emaFastHandle = iMA(_Symbol, PERIOD_CURRENT, EMA_Fast, 0, MODE_EMA, PRICE_CLOSE);
   emaSlowHandle = iMA(_Symbol, PERIOD_CURRENT, EMA_Slow, 0, MODE_EMA, PRICE_CLOSE);
   rsiHandle     = iRSI(_Symbol, PERIOD_CURRENT, RSI_Period, PRICE_CLOSE);
   atrHandle     = iATR(_Symbol, PERIOD_CURRENT, ATR_Period);

   if(emaFastHandle == INVALID_HANDLE || emaSlowHandle == INVALID_HANDLE ||
      rsiHandle == INVALID_HANDLE || atrHandle == INVALID_HANDLE)
   {
      Print("ERROR: Failed to create indicator handles");
      return INIT_FAILED;
   }

   //--- Set buffer as series
   ArraySetAsSeries(emaFastBuffer, true);
   ArraySetAsSeries(emaSlowBuffer, true);
   ArraySetAsSeries(rsiBuffer, true);
   ArraySetAsSeries(atrBuffer, true);

   //--- Record daily starting balance
   dailyStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   dailyResetTime    = TimeCurrent();

   //--- Notify dashboard of EA start
   if(EnableBridge)
      SendToDashboard("ea_started", "EA initialized on " + _Symbol);

   Print("AutoTrader EA initialized. Symbol=", _Symbol,
         " EMA(", EMA_Fast, "/", EMA_Slow, ") RSI(", RSI_Period, ")");
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   IndicatorRelease(emaFastHandle);
   IndicatorRelease(emaSlowHandle);
   IndicatorRelease(rsiHandle);
   IndicatorRelease(atrHandle);

   if(EnableBridge)
      SendToDashboard("ea_stopped", "EA removed from chart");

   Print("AutoTrader EA deinitialized. Reason=", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   //--- Only process on new bar
   datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(currentBarTime == lastBarTime) return;
   lastBarTime = currentBarTime;

   //--- Reset daily loss tracker
   ResetDailyLoss();

   //--- Check trading hours
   if(!IsTradingHour()) return;

   //--- Check daily loss limit
   if(IsDailyLossExceeded())
   {
      Print("Daily loss limit reached. Trading suspended for today.");
      return;
   }

   //--- Refresh indicator values
   if(!RefreshIndicators()) return;

   //--- Manage existing positions (trailing stop)
   ManageOpenPositions();

   //--- Check for new entry signals
   if(CountOpenPositions() < MaxOpenPositions)
   {
      int signal = GetTradeSignal();
      if(signal == 1 && EnableBuyTrades)
         OpenTrade(ORDER_TYPE_BUY);
      else if(signal == -1 && EnableSellTrades)
         OpenTrade(ORDER_TYPE_SELL);
   }

   //--- Push live stats to dashboard
   if(EnableBridge)
      PushStatsToDashboard();
}

//+------------------------------------------------------------------+
//| Refresh all indicator buffers                                    |
//+------------------------------------------------------------------+
bool RefreshIndicators()
{
   if(CopyBuffer(emaFastHandle, 0, 0, 3, emaFastBuffer) < 3) return false;
   if(CopyBuffer(emaSlowHandle, 0, 0, 3, emaSlowBuffer) < 3) return false;
   if(CopyBuffer(rsiHandle,     0, 0, 3, rsiBuffer)     < 3) return false;
   if(CopyBuffer(atrHandle,     0, 0, 3, atrBuffer)     < 3) return false;
   return true;
}

//+------------------------------------------------------------------+
//| Generate trade signal: 1=BUY, -1=SELL, 0=NONE                  |
//+------------------------------------------------------------------+
int GetTradeSignal()
{
   double emaFastCur  = emaFastBuffer[0];
   double emaFastPrev = emaFastBuffer[1];
   double emaSlowCur  = emaSlowBuffer[0];
   double emaSlowPrev = emaSlowBuffer[1];
   double rsiCur      = rsiBuffer[0];

   //--- BUY: EMA fast crosses above slow, RSI not overbought
   bool emaCrossUp   = (emaFastPrev <= emaSlowPrev) && (emaFastCur > emaSlowCur);
   bool rsiBuyFilter = (rsiCur < RSI_Overbought);

   //--- SELL: EMA fast crosses below slow, RSI not oversold
   bool emaCrossDown  = (emaFastPrev >= emaSlowPrev) && (emaFastCur < emaSlowCur);
   bool rsiSellFilter = (rsiCur > RSI_Oversold);

   if(emaCrossUp && rsiBuyFilter)   return 1;
   if(emaCrossDown && rsiSellFilter) return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| Open a trade with calculated SL/TP                              |
//+------------------------------------------------------------------+
void OpenTrade(ENUM_ORDER_TYPE orderType)
{
   double atr   = atrBuffer[0];
   double price = (orderType == ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                                                : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl, tp;
   double slDistance = atr * ATR_Multiplier_SL;
   double tpDistance = atr * ATR_Multiplier_TP;

   if(orderType == ORDER_TYPE_BUY)
   {
      sl = price - slDistance;
      tp = price + tpDistance;
   }
   else
   {
      sl = price + slDistance;
      tp = price - tpDistance;
   }

   //--- Normalize prices
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   sl = NormalizeDouble(sl, digits);
   tp = NormalizeDouble(tp, digits);

   //--- Calculate lot size based on risk %
   double lotSize = CalculateLotSize(slDistance);
   if(lotSize <= 0)
   {
      Print("Invalid lot size calculated: ", lotSize);
      return;
   }

   //--- Execute trade
   bool result = false;
   if(orderType == ORDER_TYPE_BUY)
      result = trade.Buy(lotSize, _Symbol, price, sl, tp, EA_Magic_Comment);
   else
      result = trade.Sell(lotSize, _Symbol, price, sl, tp, EA_Magic_Comment);

   if(result)
   {
      string direction = (orderType == ORDER_TYPE_BUY) ? "BUY" : "SELL";
      Print("Trade opened: ", direction, " Lot=", lotSize,
            " Price=", price, " SL=", sl, " TP=", tp);

      if(EnableBridge)
      {
         string json = BuildTradeJson("trade_opened", direction, price, sl, tp, lotSize);
         SendToDashboard("trade_opened", json);
      }
   }
   else
   {
      Print("Trade failed. Error=", GetLastError(), " RetCode=", trade.ResultRetcode());
   }
}

//+------------------------------------------------------------------+
//| Calculate lot size based on risk percentage                     |
//+------------------------------------------------------------------+
double CalculateLotSize(double slDistance)
{
   double balance      = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskAmount   = balance * (RiskPercent / 100.0);
   double tickValue    = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize     = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double pointValue   = tickValue / tickSize;
   double lotStep      = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minLot       = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot       = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);

   if(slDistance <= 0 || pointValue <= 0) return minLot;

   double lots = riskAmount / (slDistance * pointValue);
   lots = MathFloor(lots / lotStep) * lotStep;
   lots = MathMax(minLot, MathMin(maxLot, lots));

   return NormalizeDouble(lots, 2);
}

//+------------------------------------------------------------------+
//| Manage open positions - apply trailing stop                     |
//+------------------------------------------------------------------+
void ManageOpenPositions()
{
   double atr = atrBuffer[0];

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!positionInfo.SelectByIndex(i)) continue;
      if(positionInfo.Magic() != MagicNumber) continue;
      if(positionInfo.Symbol() != _Symbol) continue;

      double currentSL  = positionInfo.StopLoss();
      double openPrice  = positionInfo.PriceOpen();
      double currentBid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double currentAsk = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      int    digits     = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

      if(positionInfo.PositionType() == POSITION_TYPE_BUY)
      {
         double newSL = NormalizeDouble(currentBid - atr * ATR_Multiplier_SL, digits);
         if(newSL > currentSL && newSL < currentBid)
            trade.PositionModify(positionInfo.Ticket(), newSL, positionInfo.TakeProfit());
      }
      else if(positionInfo.PositionType() == POSITION_TYPE_SELL)
      {
         double newSL = NormalizeDouble(currentAsk + atr * ATR_Multiplier_SL, digits);
         if(newSL < currentSL && newSL > currentAsk)
            trade.PositionModify(positionInfo.Ticket(), newSL, positionInfo.TakeProfit());
      }
   }
}

//+------------------------------------------------------------------+
//| Count open positions for this EA                                |
//+------------------------------------------------------------------+
int CountOpenPositions()
{
   int count = 0;
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(positionInfo.SelectByIndex(i))
         if(positionInfo.Magic() == MagicNumber && positionInfo.Symbol() == _Symbol)
            count++;
   }
   return count;
}

//+------------------------------------------------------------------+
//| Check if within allowed trading hours                           |
//+------------------------------------------------------------------+
bool IsTradingHour()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   return (dt.hour >= TradingStartHour && dt.hour < TradingEndHour);
}

//+------------------------------------------------------------------+
//| Reset daily balance tracker at midnight                         |
//+------------------------------------------------------------------+
void ResetDailyLoss()
{
   MqlDateTime now, last;
   TimeToStruct(TimeCurrent(), now);
   TimeToStruct(dailyResetTime, last);
   if(now.day != last.day)
   {
      dailyStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      dailyResetTime    = TimeCurrent();
      Print("Daily loss tracker reset. Starting balance: ", dailyStartBalance);
   }
}

//+------------------------------------------------------------------+
//| Check if daily loss limit exceeded                              |
//+------------------------------------------------------------------+
bool IsDailyLossExceeded()
{
   double currentBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   double loss           = dailyStartBalance - currentBalance;
   double lossPct        = (loss / dailyStartBalance) * 100.0;
   return (lossPct >= MaxDailyLossPct);
}

//+------------------------------------------------------------------+
//| Build JSON payload for trade event                              |
//+------------------------------------------------------------------+
string BuildTradeJson(string eventType, string direction,
                      double price, double sl, double tp, double lots)
{
   string json = "{";
   json += "\"event\":\"" + eventType + "\",";
   json += "\"symbol\":\"" + _Symbol + "\",";
   json += "\"direction\":\"" + direction + "\",";
   json += "\"price\":" + DoubleToString(price, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS)) + ",";
   json += "\"sl\":" + DoubleToString(sl, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS)) + ",";
   json += "\"tp\":" + DoubleToString(tp, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS)) + ",";
   json += "\"lots\":" + DoubleToString(lots, 2) + ",";
   json += "\"magic\":" + IntegerToString(MagicNumber) + ",";
   json += "\"time\":\"" + TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS) + "\"";
   json += "}";
   return json;
}

//+------------------------------------------------------------------+
//| Push live account/position stats to dashboard                  |
//+------------------------------------------------------------------+
void PushStatsToDashboard()
{
   double balance   = AccountInfoDouble(ACCOUNT_BALANCE);
   double equity    = AccountInfoDouble(ACCOUNT_EQUITY);
   double profit    = AccountInfoDouble(ACCOUNT_PROFIT);
   double margin    = AccountInfoDouble(ACCOUNT_MARGIN);
   double freeMargin = AccountInfoDouble(ACCOUNT_FREEMARGIN);
   int    openCount = CountOpenPositions();

   string json = "{";
   json += "\"event\":\"stats_update\",";
   json += "\"symbol\":\"" + _Symbol + "\",";
   json += "\"balance\":" + DoubleToString(balance, 2) + ",";
   json += "\"equity\":" + DoubleToString(equity, 2) + ",";
   json += "\"profit\":" + DoubleToString(profit, 2) + ",";
   json += "\"margin\":" + DoubleToString(margin, 2) + ",";
   json += "\"freeMargin\":" + DoubleToString(freeMargin, 2) + ",";
   json += "\"openPositions\":" + IntegerToString(openCount) + ",";
   json += "\"time\":\"" + TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS) + "\"";
   json += "}";

   SendToDashboard("stats_update", json);
}

//+------------------------------------------------------------------+
//| Send data to Next.js dashboard via HTTP POST                   |
//+------------------------------------------------------------------+
void SendToDashboard(string eventType, string payload)
{
   if(!EnableBridge) return;

   string url      = DashboardURL + "/api/ea/event";
   string headers  = "Content-Type: application/json\r\n";
   uchar  postData[];
   uchar  resultData[];
   string resultHeaders;

   //--- Build JSON body
   string body;
   if(StringFind(payload, "{") == 0)
      body = payload;  // already JSON
   else
   {
      body  = "{\"event\":\"" + eventType + "\",";
      body += "\"message\":\"" + payload + "\",";
      body += "\"symbol\":\"" + _Symbol + "\",";
      body += "\"time\":\"" + TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS) + "\"}";
   }

   StringToCharArray(body, postData, 0, StringLen(body));

   int res = WebRequest("POST", url, headers, 5000, postData, resultData, resultHeaders);
   if(res == -1)
   {
      int err = GetLastError();
      if(err != 5203) // suppress "not in allowed URLs" noise after first occurrence
         Print("WebRequest error: ", err, " URL: ", url);
   }
}

//+------------------------------------------------------------------+
//| Trade transaction handler - log closed trades                   |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest     &request,
                        const MqlTradeResult      &result)
{
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
   {
      ulong dealTicket = trans.deal;
      if(HistoryDealSelect(dealTicket))
      {
         long magic = HistoryDealGetInteger(dealTicket, DEAL_MAGIC);
         if(magic != (long)MagicNumber) return;

         double dealProfit = HistoryDealGetDouble(dealTicket, DEAL_PROFIT);
         double dealPrice  = HistoryDealGetDouble(dealTicket, DEAL_PRICE);
         double dealLots   = HistoryDealGetDouble(dealTicket, DEAL_VOLUME);
         string dealSym    = HistoryDealGetString(dealTicket, DEAL_SYMBOL);
         long   dealType   = HistoryDealGetInteger(dealTicket, DEAL_TYPE);
         string direction  = (dealType == DEAL_TYPE_BUY) ? "BUY" : "SELL";

         Print("Deal closed: ", direction, " Profit=", dealProfit,
               " Price=", dealPrice, " Lots=", dealLots);

         if(EnableBridge)
         {
            string json = "{";
            json += "\"event\":\"trade_closed\",";
            json += "\"symbol\":\"" + dealSym + "\",";
            json += "\"direction\":\"" + direction + "\",";
            json += "\"price\":" + DoubleToString(dealPrice, 5) + ",";
            json += "\"lots\":" + DoubleToString(dealLots, 2) + ",";
            json += "\"profit\":" + DoubleToString(dealProfit, 2) + ",";
            json += "\"ticket\":" + IntegerToString(dealTicket) + ",";
            json += "\"magic\":" + IntegerToString(magic) + ",";
            json += "\"time\":\"" + TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS) + "\"";
            json += "}";
            SendToDashboard("trade_closed", json);
         }
      }
   }
}
//+------------------------------------------------------------------+
