namespace SaccoDB.SaccoDB;

using Microsoft.Sales.Receivables;

// Loan sub-ledger totals per loan and transaction type; used by report 90032
// "Loan GL Reconciliation" for the opening balances.
query 90032 "Loan Sub-ledger Balances"
{
    QueryType = Normal;
    Caption = 'Loan Sub-ledger Balances';

    elements
    {
        dataitem(DetCustLedgEntry; "Detailed Cust. Ledg. Entry")
        {
            column(LoanNo; "Loan No.") { }
            column(TransactionType; "Transaction Type") { }
            column(AmountLCY; "Amount (LCY)")
            {
                Method = Sum;
            }
            filter(PostingDate; "Posting Date") { }
            filter(EntryType; "Entry Type") { }
            filter(GlobalDim2; "Initial Entry Global Dim. 2") { }
        }
    }
}
