//+------------------------------------------------------------------+
//|                                                  AutoTrader.mq5  |
//|                        MT5 Expert Advisor - Auto Trading System  |
//|  Strategy : EMA Crossover + RSI + MACD + HTF Trend Filter       |
//|  Bridge   : Sends trade events to Next.js dashboard via HTTP     |
//|  v2.0 - Profitability improvements                               |
//+------------------------------------------------------------------+
#property copyright "AutoTrader EA"
#property version   "2.00"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\DealInfo.mqh>

//--- Input Parameters
input group "=== Strategy Settings ==="
input int      EMA_Fast          = 9;           // Fast EMA period
input int      EMA_Slow          = 21;          // Slow EMA period
input int      RSI_Period        = 14;          // RSI period
input double   RSI_Overbought    = 65.0;        // RSI overbought level (tighter than 70)
input double   RSI_Oversold      = 35.0;        // RSI oversold level (tighter than 30)
input double   RSI_BullMin       = 45.0;        // Min RSI for BUY entry (momentum confirmation)
input double   RSI_BearMax       = 55.0;        // Max RSI for SELL entry (momentum confirmation)

input group "=== Higher Timeframe Trend Filter ==="
input ENUM_TIMEFRAMES HTF_Period = PERIOD_H4;   // Higher timeframe for trend filter
input int      HTF_EMA_Period    = 50;          // HTF EMA period for trend direction
input bool     EnableHTFFilter   = true;        // Enable higher timeframe trend filter

input group "=== MACD Confirmation ==="
input bool     EnableMACD        = true;        // Enable MACD confirmation
input int      MACD_Fast         = 12;          // MACD fast EMA
input int      MACD_Slow         = 26;          // MACD slow EMA
input int      MACD_Signal       = 9;           // MACD signal period

input group "=== Session Filter ==="
input bool     EnableSessionFilter = true;      // Only trade peak liquidity sessions
input int      London_Start      = 7;           // London session start (server time)
input int      London_End        = 16;          // London session end
input int      NY_Start          = 13;          // New York session start
input int      NY_End            = 21;          // New York session end

input group "=== Risk Management ==="
input double   RiskPercent       = 1.0;         // Risk per trade (% of balance)
input double   ATR_Multiplier_SL = 1.5;         // ATR multiplier for Stop Loss
input double   ATR_Multiplier_TP = 3.0;         // ATR multiplier for Take Profit
input int      ATR_Period        = 14;          // ATR period
input int      MaxOpenPositions  = 2;           // Maximum simultaneous positions (reduced for better risk)
input double   MaxDailyLossPct   = 2.0;         // Max daily loss % (tighter: 2% vs 3%)
input int      MaxConsecLosses   = 3;           // Pause after N consecutive losses
input bool     EnableBreakeven   = true;        // Move SL to breakeven at 1:1 R:R
input double   BreakevenATR      = 1.0;         // ATR multiplier to trigger breakeven
input bool     EnablePartialClose = true;       // Partial close at 1:1 R:R
input double   PartialClosePct   = 50.0;        // % of position to close at 1:1

input group "=== Dashboard Bridge ==="
input string   DashboardURL      = "http://localhost:3000"; // Next.js dashboard URL
input bool     EnableBridge      = true;        // Send data to dashboard
input string   EA_Magic_Comment  = "AutoTrader_v2"; // Trade comment / identifier

input group "=== EA Settings ==="
input ulong    MagicNumber       = 20240102;    // EA Magic Number
input bool     EnableBuyTrades   = true;        // Allow BUY trades
input bool     EnableSellTrades  = true;        // Allow SELL trades

//--- Global Variables
CTrade         trade;
CPositionInfo  positionInfo;
CDealInfo      dealInfo;

int            emaFastHandle;
int            emaSlowHandle;
int            rsiHandle;
int            atrHandle;
int            htfEmaHandle;
int            macdHandle;

double         emaFastBuffer[];
double         emaSlowBuffer[];
double         rsiBuffer[];
double         atrBuffer[];
double         htfEmaBuffer[];
double         macdMainBuffer[];
double         macdSignalBuffer[];

datetime       lastBarTime       = 0;
double         dailyStartBalance = 0;
datetime       dailyResetTime    = 0;
int            consecLosses      = 0;
bool           pausedByConsecLoss = false;

// Track which positions have had partial close applied
ulong          partialClosedTickets[];
ulong          breakevenTickets[];

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(10);
   trade.SetTypeFilling(ORDER_FILLING_IOC);

   //--- Indicator handles
   emaFastHandle = iMA(_Symbol, PERIOD_CURRENT, EMA_Fast, 0, MODE_EMA, PRICE_CLOSE);
   emaSlowHandle = iMA(_Symbol, PERIOD_CURRENT, EMA_Slow, 0, MODE_EMA, PRICE_CLOSE);
   rsiHandle     = iRSI(_Symbol, PERIOD_CURRENT, RSI_Period, PRICE_CLOSE);
   atrHandle     = iATR(_Symbol, PERIOD_CURRENT, ATR_Period);
   htfEmaHandle  = iMA(_Symbol, HTF_Period, HTF_EMA_Period, 0, MODE_EMA, PRICE_CLOSE);
   macdHandle    = iMACD(_Symbol, PERIOD_CURRENT, MACD_Fast, MACD_Slow, MACD_Signal, PRICE_CLOSE);

   if(emaFastHandle == INVALID_HANDLE || emaSlowHandle == INVALID_HANDLE ||
      rsiHandle == INVALID_HANDLE || atrHandle == INVALID_HANDLE ||
      htfEmaHandle == INVALID_HANDLE || macdHandle == INVALID_HANDLE)
   {
      Print("ERROR: Failed to create indicator handles");
      return INIT_FAILED;
   }

   ArraySetAsSeries(emaFastBuffer, true);
   ArraySetAsSeries(emaSlowBuffer, true);
   ArraySetAsSeries(rsiBuffer, true);
   ArraySetAsSeries(atrBuffer, true);
   ArraySetAsSeries(htfEmaBuffer, true);
   ArraySetAsSeries(macdMainBuffer, true);
   ArraySetAsSeries(macdSignalBuffer, true);

   dailyStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   dailyResetTime    = TimeCurrent();
   consecLosses      = 0;
   pausedByConsecLoss = false;

   ArrayResize(partialClosedTickets, 0);
   ArrayResize(breakevenTickets, 0);

   if(EnableBridge)
      SendToDashboard("ea_started", "AutoTrader v2.0 initialized on " + _Symbol +
                      " HTF=" + EnumToString(HTF_Period) +
                      " MACD=" + (EnableMACD ? "ON" : "OFF") +
                      " Session=" + (EnableSessionFilter ? "ON" : "OFF"));

   Print("AutoTrader v2.0 initialized. Symbol=", _Symbol,
         " EMA(", EMA_Fast, "/", EMA_Slow, ") RSI(", RSI_Period, ")",
         " HTF=", EnumToString(HTF_Period), " EMA(", HTF_EMA_Period, ")");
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
   IndicatorRelease(htfEmaHandle);
   IndicatorRelease(macdHandle);

   if(EnableBridge)
      SendToDashboard("ea_stopped", "EA removed from chart");

   Print("AutoTrader v2.0 deinitialized. Reason=", reason);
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

   ResetDailyLoss();

   if(!IsTradingSession()) return;

   if(IsDailyLossExceeded())
   {
      Print("Daily loss limit reached. Trading suspended for today.");
      if(EnableBridge)
         SendToDashboard("daily_loss_limit", "Daily loss limit reached - trading suspended");
      return;
   }

   if(pausedByConsecLoss)
   {
      Print("Paused after ", MaxConsecLosses, " consecutive losses. Waiting for manual reset or new day.");
      return;
   }

   if(!RefreshIndicators()) return;

   ManageOpenPositions();

   if(CountOpenPositions() < MaxOpenPositions)
   {
      int signal = GetTradeSignal();
      if(signal == 1 && EnableBuyTrades)
         OpenTrade(ORDER_TYPE_BUY);
      else if(signal == -1 && EnableSellTrades)
         OpenTrade(ORDER_TYPE_SELL);
   }

   if(EnableBridge)
      PushStatsToDashboard();
}

//+------------------------------------------------------------------+
//| Refresh all indicator buffers                                    |
//+------------------------------------------------------------------+
bool RefreshIndicators()
{
   if(CopyBuffer(emaFastHandle, 0, 0, 4, emaFastBuffer)    < 4) return false;
   if(CopyBuffer(emaSlowHandle, 0, 0, 4, emaSlowBuffer)    < 4) return false;
   if(CopyBuffer(rsiHandle,     0, 0, 3, rsiBuffer)        < 3) return false;
   if(CopyBuffer(atrHandle,     0, 0, 3, atrBuffer)        < 3) return false;
   if(CopyBuffer(htfEmaHandle,  0, 0, 3, htfEmaBuffer)     < 3) return false;
   if(CopyBuffer(macdHandle,    0, 0, 3, macdMainBuffer)   < 3) return false;
   if(CopyBuffer(macdHandle,    1, 0, 3, macdSignalBuffer) < 3) return false;
   return true;
}

//+------------------------------------------------------------------+
//| Generate trade signal with multi-filter confluence              |
//| Returns: 1=BUY, -1=SELL, 0=NONE                                |
//+------------------------------------------------------------------+
int GetTradeSignal()
{
   double emaFastCur  = emaFastBuffer[0];
   double emaFastPrev = emaFastBuffer[1];
   double emaSlowCur  = emaSlowBuffer[0];
   double emaSlowPrev = emaSlowBuffer[1];
   double rsiCur      = rsiBuffer[0];
   double htfEma      = htfEmaBuffer[0];
   double currentPrice = (SymbolInfoDouble(_Symbol, SYMBOL_BID) + SymbolInfoDouble(_Symbol, SYMBOL_ASK)) / 2.0;
   double macdMain    = macdMainBuffer[0];
   double macdMainPrev = macdMainBuffer[1];
   double macdSig     = macdSignalBuffer[0];
   double macdSigPrev = macdSignalBuffer[1];

   //--- 1. EMA crossover on current timeframe
   bool emaCrossUp   = (emaFastPrev <= emaSlowPrev) && (emaFastCur > emaSlowCur);
   bool emaCrossDown = (emaFastPrev >= emaSlowPrev) && (emaFastCur < emaSlowCur);

   //--- 2. HTF trend filter: price must be on correct side of HTF EMA
   bool htfBullish = !EnableHTFFilter || (currentPrice > htfEma);
   bool htfBearish = !EnableHTFFilter || (currentPrice < htfEma);

   //--- 3. RSI filter: in valid zone (not extreme + showing momentum)
   bool rsiBuy  = (rsiCur < RSI_Overbought) && (rsiCur > RSI_BullMin);
   bool rsiSell = (rsiCur > RSI_Oversold)   && (rsiCur < RSI_BearMax);

   //--- 4. MACD confirmation: histogram crossing zero in trade direction
   bool macdBullish = !EnableMACD || ((macdMainPrev <= macdSigPrev) && (macdMain > macdSig) && macdMain > 0);
   bool macdBearish = !EnableMACD || ((macdMainPrev >= macdSigPrev) && (macdMain < macdSig) && macdMain < 0);

   //--- BUY: all filters aligned bullish
   if(emaCrossUp && htfBullish && rsiBuy && macdBullish)
      return 1;

   //--- SELL: all filters aligned bearish
   if(emaCrossDown && htfBearish && rsiSell && macdBearish)
      return -1;

   return 0;
}

//+------------------------------------------------------------------+
//| Check if within valid trading session                           |
//+------------------------------------------------------------------+
bool IsTradingSession()
{
   if(!EnableSessionFilter) return true;

   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   int h = dt.hour;

   bool inLondon = (h >= London_Start && h < London_End);
   bool inNY     = (h >= NY_Start     && h < NY_End);

   return (inLondon || inNY);
}

//+------------------------------------------------------------------+
//| Open a trade with calculated SL/TP                              |
//+------------------------------------------------------------------+
void OpenTrade(ENUM_ORDER_TYPE orderType)
{
   double atr   = atrBuffer[0];
   double price = (orderType == ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                                                : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double slDistance = atr * ATR_Multiplier_SL;
   double tpDistance = atr * ATR_Multiplier_TP;

   double sl, tp;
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

   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   sl = NormalizeDouble(sl, digits);
   tp = NormalizeDouble(tp, digits);

   double lotSize = CalculateLotSize(slDistance);
   if(lotSize <= 0)
   {
      Print("Invalid lot size: ", lotSize);
      return;
   }

   bool result = false;
   if(orderType == ORDER_TYPE_BUY)
      result = trade.Buy(lotSize, _Symbol, price, sl, tp, EA_Magic_Comment);
   else
      result = trade.Sell(lotSize, _Symbol, price, sl, tp, EA_Magic_Comment);

   if(result)
   {
      string direction = (orderType == ORDER_TYPE_BUY) ? "BUY" : "SELL";
      ulong ticket = trade.ResultOrder();
      Print("Trade opened: ", direction, " Ticket=", ticket, " Lot=", lotSize,
            " Price=", price, " SL=", sl, " TP=", tp,
            " R:R=", DoubleToString(tpDistance / slDistance, 2));

      if(EnableBridge)
      {
         string json = BuildTradeJson("trade_opened", direction, price, sl, tp, lotSize, ticket);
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
   double balance    = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskAmount = balance * (RiskPercent / 100.0);
   double tickValue  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double pointValue = tickValue / tickSize;
   double lotStep    = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minLot     = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot     = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);

   if(slDistance <= 0 || pointValue <= 0) return minLot;

   double lots = riskAmount / (slDistance * pointValue);
   lots = MathFloor(lots / lotStep) * lotStep;
   lots = MathMax(minLot, MathMin(maxLot, lots));

   return NormalizeDouble(lots, 2);
}

//+------------------------------------------------------------------+
//| Manage open positions: trailing stop, breakeven, partial close  |
//+------------------------------------------------------------------+
void ManageOpenPositions()
{
   double atr     = atrBuffer[0];
   int    digits  = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double bid     = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask     = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!positionInfo.SelectByIndex(i)) continue;
      if(positionInfo.Magic() != MagicNumber) continue;
      if(positionInfo.Symbol() != _Symbol) continue;

      ulong  ticket     = positionInfo.Ticket();
      double openPrice  = positionInfo.PriceOpen();
      double currentSL  = positionInfo.StopLoss();
      double currentTP  = positionInfo.TakeProfit();
      double lots       = positionInfo.Volume();
      double slDistance = atr * ATR_Multiplier_SL;
      double beDistance = atr * BreakevenATR;

      bool isBuy  = (positionInfo.PositionType() == POSITION_TYPE_BUY);
      bool isSell = (positionInfo.PositionType() == POSITION_TYPE_SELL);

      if(isBuy)
      {
         double profitDistance = bid - openPrice;

         //--- Partial close at 1:1 (SL distance in profit)
         if(EnablePartialClose && profitDistance >= slDistance)
         {
            if(!IsTicketInArray(partialClosedTickets, ticket))
            {
               double closeLots = NormalizeDouble(lots * (PartialClosePct / 100.0),
                                                  GetLotDecimals());
               closeLots = MathMax(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), closeLots);
               if(closeLots < lots && trade.PositionClosePartial(ticket, closeLots))
               {
                  AddTicketToArray(partialClosedTickets, ticket);
                  Print("Partial close BUY ticket=", ticket, " lots=", closeLots);
                  if(EnableBridge)
                     SendToDashboard("partial_close", "{\"event\":\"partial_close\",\"ticket\":" +
                                     IntegerToString(ticket) + ",\"direction\":\"BUY\",\"lots\":" +
                                     DoubleToString(closeLots, 2) + "}");
               }
            }
         }

         //--- Breakeven stop
         if(EnableBreakeven && profitDistance >= beDistance)
         {
            if(!IsTicketInArray(breakevenTickets, ticket))
            {
               double newSL = NormalizeDouble(openPrice + SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 2, digits);
               if(newSL > currentSL)
               {
                  if(trade.PositionModify(ticket, newSL, currentTP))
                  {
                     AddTicketToArray(breakevenTickets, ticket);
                     Print("Breakeven set BUY ticket=", ticket, " SL=", newSL);
                  }
               }
            }
         }

         //--- Trailing stop (only trail past breakeven)
         if(IsTicketInArray(breakevenTickets, ticket))
         {
            double newSL = NormalizeDouble(bid - atr * ATR_Multiplier_SL, digits);
            if(newSL > currentSL && newSL < bid)
               trade.PositionModify(ticket, newSL, currentTP);
         }
      }
      else if(isSell)
      {
         double profitDistance = openPrice - ask;

         //--- Partial close at 1:1
         if(EnablePartialClose && profitDistance >= slDistance)
         {
            if(!IsTicketInArray(partialClosedTickets, ticket))
            {
               double closeLots = NormalizeDouble(lots * (PartialClosePct / 100.0),
                                                  GetLotDecimals());
               closeLots = MathMax(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), closeLots);
               if(closeLots < lots && trade.PositionClosePartial(ticket, closeLots))
               {
                  AddTicketToArray(partialClosedTickets, ticket);
                  Print("Partial close SELL ticket=", ticket, " lots=", closeLots);
               }
            }
         }

         //--- Breakeven stop
         if(EnableBreakeven && profitDistance >= beDistance)
         {
            if(!IsTicketInArray(breakevenTickets, ticket))
            {
               double newSL = NormalizeDouble(openPrice - SymbolInfoDouble(_Symbol, SYMBOL_POINT) * 2, digits);
               if(newSL < currentSL || currentSL == 0)
               {
                  if(trade.PositionModify(ticket, newSL, currentTP))
                  {
                     AddTicketToArray(breakevenTickets, ticket);
                     Print("Breakeven set SELL ticket=", ticket, " SL=", newSL);
                  }
               }
            }
         }

         //--- Trailing stop
         if(IsTicketInArray(breakevenTickets, ticket))
         {
            double newSL = NormalizeDouble(ask + atr * ATR_Multiplier_SL, digits);
            if((newSL < currentSL || currentSL == 0) && newSL > ask)
               trade.PositionModify(ticket, newSL, currentTP);
         }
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
//| Reset daily balance tracker at midnight                         |
//+------------------------------------------------------------------+
void ResetDailyLoss()
{
   MqlDateTime now, last;
   TimeToStruct(TimeCurrent(), now);
   TimeToStruct(dailyResetTime, last);
   if(now.day != last.day)
   {
      dailyStartBalance  = AccountInfoDouble(ACCOUNT_BALANCE);
      dailyResetTime     = TimeCurrent();
      //--- Reset consecutive loss pause at new day
      if(pausedByConsecLoss)
      {
         consecLosses      = 0;
         pausedByConsecLoss = false;
         Print("New day: consecutive loss pause lifted. Balance=", dailyStartBalance);
         if(EnableBridge)
            SendToDashboard("consec_loss_reset", "New day - consecutive loss pause cleared");
      }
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
   double lossPct        = (dailyStartBalance > 0) ? (loss / dailyStartBalance) * 100.0 : 0;
   return (lossPct >= MaxDailyLossPct);
}

//+------------------------------------------------------------------+
//| Build JSON payload for trade event                              |
//+------------------------------------------------------------------+
string BuildTradeJson(string eventType, string direction,
                      double price, double sl, double tp, double lots, ulong ticket = 0)
{
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   string json = "{";
   json += "\"event\":\"" + eventType + "\",";
   json += "\"symbol\":\"" + _Symbol + "\",";
   json += "\"direction\":\"" + direction + "\",";
   json += "\"price\":" + DoubleToString(price, digits) + ",";
   json += "\"sl\":" + DoubleToString(sl, digits) + ",";
   json += "\"tp\":" + DoubleToString(tp, digits) + ",";
   json += "\"lots\":" + DoubleToString(lots, 2) + ",";
   if(ticket > 0) json += "\"ticket\":" + IntegerToString(ticket) + ",";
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
   double balance    = AccountInfoDouble(ACCOUNT_BALANCE);
   double equity     = AccountInfoDouble(ACCOUNT_EQUITY);
   double profit     = AccountInfoDouble(ACCOUNT_PROFIT);
   double margin     = AccountInfoDouble(ACCOUNT_MARGIN);
   double freeMargin = AccountInfoDouble(ACCOUNT_FREEMARGIN);
   int    openCount  = CountOpenPositions();

   string json = "{";
   json += "\"event\":\"stats_update\",";
   json += "\"symbol\":\"" + _Symbol + "\",";
   json += "\"balance\":" + DoubleToString(balance, 2) + ",";
   json += "\"equity\":" + DoubleToString(equity, 2) + ",";
   json += "\"profit\":" + DoubleToString(profit, 2) + ",";
   json += "\"margin\":" + DoubleToString(margin, 2) + ",";
   json += "\"freeMargin\":" + DoubleToString(freeMargin, 2) + ",";
   json += "\"openPositions\":" + IntegerToString(openCount) + ",";
   json += "\"consecLosses\":" + IntegerToString(consecLosses) + ",";
   json += "\"paused\":" + (pausedByConsecLoss ? "true" : "false") + ",";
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

   string url     = DashboardURL + "/api/ea/event";
   string headers = "Content-Type: application/json\r\n";
   uchar  postData[];
   uchar  resultData[];
   string resultHeaders;

   string body;
   if(StringFind(payload, "{") == 0)
      body = payload;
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
      if(err != 5203)
         Print("WebRequest error: ", err, " URL: ", url);
   }
}

//+------------------------------------------------------------------+
//| Trade transaction handler - log closed trades, track consec     |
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

         long   entryType  = HistoryDealGetInteger(dealTicket, DEAL_ENTRY);
         if(entryType != DEAL_ENTRY_OUT && entryType != DEAL_ENTRY_INOUT) return;

         double dealProfit = HistoryDealGetDouble(dealTicket, DEAL_PROFIT);
         double dealPrice  = HistoryDealGetDouble(dealTicket, DEAL_PRICE);
         double dealLots   = HistoryDealGetDouble(dealTicket, DEAL_VOLUME);
         string dealSym    = HistoryDealGetString(dealTicket, DEAL_SYMBOL);
         long   dealType   = HistoryDealGetInteger(dealTicket, DEAL_TYPE);
         string direction  = (dealType == DEAL_TYPE_BUY) ? "BUY" : "SELL";

         //--- Track consecutive losses
         if(dealProfit < 0)
         {
            consecLosses++;
            Print("Loss recorded. Consecutive losses: ", consecLosses);
            if(consecLosses >= MaxConsecLosses)
            {
               pausedByConsecLoss = true;
               Print("Max consecutive losses (", MaxConsecLosses, ") reached. EA paused until new day.");
               if(EnableBridge)
                  SendToDashboard("consec_loss_pause",
                                  "{\"event\":\"consec_loss_pause\",\"count\":" +
                                  IntegerToString(consecLosses) + ",\"symbol\":\"" + _Symbol + "\"}");
            }
         }
         else if(dealProfit > 0)
         {
            consecLosses = 0; // reset on win
         }

         Print("Deal closed: ", direction, " Profit=", dealProfit,
               " Price=", dealPrice, " Lots=", dealLots, " ConsecLosses=", consecLosses);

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
            json += "\"consecLosses\":" + IntegerToString(consecLosses) + ",";
            json += "\"time\":\"" + TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS) + "\"";
            json += "}";
            SendToDashboard("trade_closed", json);
         }

         //--- Remove from tracking arrays on full close
         RemoveTicketFromArray(partialClosedTickets, (ulong)dealTicket);
         RemoveTicketFromArray(breakevenTickets, (ulong)dealTicket);
      }
   }
}

//+------------------------------------------------------------------+
//| Ticket array helpers                                            |
//+------------------------------------------------------------------+
bool IsTicketInArray(ulong &arr[], ulong ticket)
{
   for(int i = 0; i < ArraySize(arr); i++)
      if(arr[i] == ticket) return true;
   return false;
}

void AddTicketToArray(ulong &arr[], ulong ticket)
{
   if(IsTicketInArray(arr, ticket)) return;
   int sz = ArraySize(arr);
   ArrayResize(arr, sz + 1);
   arr[sz] = ticket;
}

void RemoveTicketFromArray(ulong &arr[], ulong ticket)
{
   int sz = ArraySize(arr);
   for(int i = 0; i < sz; i++)
   {
      if(arr[i] == ticket)
      {
         for(int j = i; j < sz - 1; j++)
            arr[j] = arr[j + 1];
         ArrayResize(arr, sz - 1);
         return;
      }
   }
}

//+------------------------------------------------------------------+
//| Get lot size decimal places from lot step                       |
//+------------------------------------------------------------------+
int GetLotDecimals()
{
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(lotStep >= 1.0) return 0;
   if(lotStep >= 0.1) return 1;
   return 2;
}
//+------------------------------------------------------------------+
