codeunit 50806 "Smart Cash Entry Deletion"
{
    // Shared by Delete Smart Cash Lifecycle and Reset Smart Cash Lifecycle.
    // Collects the transactions of Smart Cash lifecycle postings (30-day rollover interest, default penalty and
    // deposit recovery), checks them and PERMANENTLY deletes them, keeping a copy in Smart Cash Deleted Entries.
    //
    // Safeguards:
    // - Whole transactions only: every G/L entry, customer ledger entry and detailed entry of the posting
    //   goes together, so the G/L stays balanced. Reversals posted for these entries go too.
    // - Refused when a transaction holds anything other than lifecycle entries, when an entry has been
    //   applied to another entry (unapply first), or when vendor, bank or VAT entries are involved.
    // Call CheckTransactions for everything before DeleteTransactions, so nothing is deleted if any check fails.

    Permissions = tabledata "G/L Entry" = rd,
                  tabledata "Cust. Ledger Entry" = rd,
                  tabledata "Detailed Cust. Ledg. Entry" = rd,
                  tabledata "Vendor Ledger Entry" = r,
                  tabledata "Bank Account Ledger Entry" = r,
                  tabledata "VAT Entry" = r;

    var
        Transactions: List of [Integer];
        DeletedCount: Integer;
        // Must match the descriptions the Loan Default Lifecycle report posts.
        RolloverDescTok: Label '30 day rollover interest - %1', Locked = true;
        PenaltyDescTok: Label 'Default penalty - %1', Locked = true;
        RecoveryDescTok: Label 'Deposit recovery - %1', Locked = true;
        ReversedSuffixTok: Label ' (reversed)', Locked = true;
        LifecycleEntriesFilterTok: Label '30 day rollover interest - *|Default penalty - *|Deposit recovery - *', Locked = true;
        GLEntryTxt: Label 'G/L Entry', Locked = true;
        CustLedgerEntryTxt: Label 'Cust. Ledger Entry', Locked = true;
        DetailedEntryTxt: Label 'Detailed Cust. Ledg. Entry', Locked = true;
        NotLifecycleErr: Label 'Nothing was deleted. Transaction %1 also contains entry %2 (%3), which is not a Smart Cash lifecycle entry.', Comment = '%1 = transaction no., %2 = entry no., %3 = description';
        AppliedErr: Label 'Nothing was deleted. Ledger entry %1 (%2) has been applied to another entry. Unapply it first, then run this again.', Comment = '%1 = entry no., %2 = description';
        UnbalancedErr: Label 'Nothing was deleted. The G/L entries of transaction %1 do not balance (%2).', Comment = '%1 = transaction no., %2 = amount';
        OtherLedgerErr: Label 'Nothing was deleted. Transaction %1 has %2 entries, which this report does not delete.', Comment = '%1 = transaction no., %2 = table name';

    procedure RolloverDescription(LoanNo: Code[20]): Text[100]
    begin
        exit(CopyStr(StrSubstNo(RolloverDescTok, LoanNo), 1, 100));
    end;

    procedure PenaltyDescription(LoanNo: Code[20]): Text[100]
    begin
        exit(CopyStr(StrSubstNo(PenaltyDescTok, LoanNo), 1, 100));
    end;

    procedure RecoveryDescription(LoanNo: Code[20]): Text[100]
    begin
        exit(CopyStr(StrSubstNo(RecoveryDescTok, LoanNo), 1, 100));
    end;

    procedure LifecycleEntriesFilter(): Text
    begin
        exit(LifecycleEntriesFilterTok);
    end;

    procedure TransactionCount(): Integer
    begin
        exit(Transactions.Count());
    end;

    procedure DeletedEntryCount(): Integer
    begin
        exit(DeletedCount);
    end;

    /// <summary>
    /// Adds the transactions of the loan-account entries with exactly OriginalDescription (and of any reversal
    /// posted for them) to the list to delete. FromDate, ToDate and DocumentNo are optional (blank = no limit).
    /// Returns the number of original entries and adds their amounts to Total.
    /// </summary>
    procedure CollectEntries(Loan: Record Loans; FromDate: Date; ToDate: Date; DocumentNo: Code[20]; OriginalDescription: Text[100]; var Total: Decimal): Integer
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
        ReversalEntry: Record "Cust. Ledger Entry";
        Found: Integer;
    begin
        if Loan."Loan Account" = '' then
            exit(0);
        CustLedgerEntry.SetRange("Customer No.", Loan."Loan Account");
        CustLedgerEntry.SetRange("Loan No.", Loan."No.");
        if ToDate <> 0D then
            CustLedgerEntry.SetRange("Posting Date", FromDate, ToDate)
        else
            if FromDate <> 0D then
                CustLedgerEntry.SetFilter("Posting Date", '%1..', FromDate);
        if DocumentNo <> '' then
            CustLedgerEntry.SetRange("Document No.", DocumentNo);

        CustLedgerEntry.SetRange(Description, OriginalDescription);
        if CustLedgerEntry.FindSet() then
            repeat
                CustLedgerEntry.CalcFields(Amount);
                AddTransaction(CustLedgerEntry."Transaction No.");
                Total += Abs(CustLedgerEntry.Amount);
                Found += 1;
                // A reversal posted for it (possibly with another document no. or date) must go too,
                // or the loan would be left with only the reversing half.
                if CustLedgerEntry."Reversed by Entry No." <> 0 then
                    if ReversalEntry.Get(CustLedgerEntry."Reversed by Entry No.") then
                        AddTransaction(ReversalEntry."Transaction No.");
            until CustLedgerEntry.Next() = 0;

        // Reversals within the same filters that were not linked to their original.
        if Found > 0 then begin
            CustLedgerEntry.SetRange(Description, CopyStr(OriginalDescription + ReversedSuffixTok, 1, 100));
            if CustLedgerEntry.FindSet() then
                repeat
                    AddTransaction(CustLedgerEntry."Transaction No.");
                until CustLedgerEntry.Next() = 0;
        end;
        exit(Found);
    end;

    /// <summary>
    /// Errors (nothing deleted yet) unless every collected transaction can be deleted safely.
    /// </summary>
    procedure CheckTransactions()
    var
        TransactionNo: Integer;
    begin
        foreach TransactionNo in Transactions do
            CheckTransaction(TransactionNo);
    end;

    /// <summary>
    /// Deletes every collected transaction, keeping a copy in Smart Cash Deleted Entries. Returns the number of entries deleted.
    /// </summary>
    procedure DeleteTransactions(): Integer
    var
        TransactionNo: Integer;
    begin
        foreach TransactionNo in Transactions do
            DeleteTransaction(TransactionNo);
        exit(DeletedCount);
    end;

    local procedure AddTransaction(TransactionNo: Integer)
    begin
        if (TransactionNo <> 0) and not Transactions.Contains(TransactionNo) then
            Transactions.Add(TransactionNo);
    end;

    local procedure CheckTransaction(TransactionNo: Integer)
    var
        GLEntry: Record "G/L Entry";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        DetCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        BankAccountLedgerEntry: Record "Bank Account Ledger Entry";
        VATEntry: Record "VAT Entry";
    begin
        CustLedgerEntry.SetRange("Transaction No.", TransactionNo);
        if CustLedgerEntry.FindSet() then
            repeat
                if (CustLedgerEntry."Loan No." = '') or not IsLifecycleDescription(CustLedgerEntry.Description) then
                    Error(NotLifecycleErr, TransactionNo, CustLedgerEntry."Entry No.", CustLedgerEntry.Description);
                // Every detailed entry of the entry must belong to this posting: anything else is an application.
                DetCustLedgEntry.Reset();
                DetCustLedgEntry.SetRange("Cust. Ledger Entry No.", CustLedgerEntry."Entry No.");
                DetCustLedgEntry.SetFilter("Transaction No.", '<>%1', TransactionNo);
                if not DetCustLedgEntry.IsEmpty() then
                    Error(AppliedErr, CustLedgerEntry."Entry No.", CustLedgerEntry.Description);
            until CustLedgerEntry.Next() = 0;

        DetCustLedgEntry.Reset();
        DetCustLedgEntry.SetRange("Transaction No.", TransactionNo);
        DetCustLedgEntry.SetFilter("Entry Type", '<>%1', DetCustLedgEntry."Entry Type"::"Initial Entry");
        if DetCustLedgEntry.FindFirst() then
            if CustLedgerEntry.Get(DetCustLedgEntry."Cust. Ledger Entry No.") then
                Error(AppliedErr, CustLedgerEntry."Entry No.", CustLedgerEntry.Description)
            else
                Error(AppliedErr, DetCustLedgEntry."Cust. Ledger Entry No.", '');

        GLEntry.SetRange("Transaction No.", TransactionNo);
        GLEntry.CalcSums(Amount);
        if GLEntry.Amount <> 0 then
            Error(UnbalancedErr, TransactionNo, GLEntry.Amount);

        VendorLedgerEntry.SetRange("Transaction No.", TransactionNo);
        if not VendorLedgerEntry.IsEmpty() then
            Error(OtherLedgerErr, TransactionNo, VendorLedgerEntry.TableCaption());
        BankAccountLedgerEntry.SetRange("Transaction No.", TransactionNo);
        if not BankAccountLedgerEntry.IsEmpty() then
            Error(OtherLedgerErr, TransactionNo, BankAccountLedgerEntry.TableCaption());
        VATEntry.SetRange("Transaction No.", TransactionNo);
        if not VATEntry.IsEmpty() then
            Error(OtherLedgerErr, TransactionNo, VATEntry.TableCaption());
    end;

    local procedure IsLifecycleDescription(Description: Text): Boolean
    begin
        exit(Description.StartsWith('30 day rollover interest - ') or
            Description.StartsWith('Default penalty - ') or
            Description.StartsWith('Deposit recovery - '));
    end;

    local procedure DeleteTransaction(TransactionNo: Integer)
    var
        GLEntry: Record "G/L Entry";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        DetCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        Archive: Record "Smart Cash Deleted Entry";
    begin
        DetCustLedgEntry.SetRange("Transaction No.", TransactionNo);
        if DetCustLedgEntry.FindSet() then
            repeat
                InitArchive(Archive, DetailedEntryTxt, DetCustLedgEntry."Entry No.", TransactionNo,
                    DetCustLedgEntry."Posting Date", DetCustLedgEntry."Document No.", DetCustLedgEntry."Customer No.",
                    '', DetCustLedgEntry.Amount, DetCustLedgEntry."Loan No.", DetCustLedgEntry."User ID");
                Archive."Transaction Type" := DetCustLedgEntry."Transaction Type";
                Archive."Entry Type" := Format(DetCustLedgEntry."Entry Type");
                Archive.Insert();
            until DetCustLedgEntry.Next() = 0;
        DetCustLedgEntry.DeleteAll();

        CustLedgerEntry.SetRange("Transaction No.", TransactionNo);
        if CustLedgerEntry.FindSet() then
            repeat
                CustLedgerEntry.CalcFields(Amount);
                InitArchive(Archive, CustLedgerEntryTxt, CustLedgerEntry."Entry No.", TransactionNo,
                    CustLedgerEntry."Posting Date", CustLedgerEntry."Document No.", CustLedgerEntry."Customer No.",
                    CustLedgerEntry.Description, CustLedgerEntry.Amount, CustLedgerEntry."Loan No.", CustLedgerEntry."User ID");
                Archive."Transaction Type" := CustLedgerEntry."Transaction Type";
                Archive.Insert();
            until CustLedgerEntry.Next() = 0;
        CustLedgerEntry.DeleteAll();

        GLEntry.SetRange("Transaction No.", TransactionNo);
        if GLEntry.FindSet() then
            repeat
                InitArchive(Archive, GLEntryTxt, GLEntry."Entry No.", TransactionNo,
                    GLEntry."Posting Date", GLEntry."Document No.", GLEntry."G/L Account No.",
                    GLEntry.Description, GLEntry.Amount, '', GLEntry."User ID");
                Archive.Insert();
            until GLEntry.Next() = 0;
        GLEntry.DeleteAll();
    end;

    local procedure InitArchive(var Archive: Record "Smart Cash Deleted Entry"; SourceTable: Text; OriginalEntryNo: Integer; TransactionNo: Integer; PostingDate: Date; DocumentNo: Code[20]; AccountNo: Code[20]; Description: Text; Amount: Decimal; LoanNo: Code[50]; CreatedBy: Code[50])
    begin
        Archive.Init();
        Archive."Entry No." := 0;
        Archive."Deleted At" := CurrentDateTime();
        Archive."Deleted By" := CopyStr(UserId(), 1, MaxStrLen(Archive."Deleted By"));
        Archive."Source Table" := CopyStr(SourceTable, 1, MaxStrLen(Archive."Source Table"));
        Archive."Original Entry No." := OriginalEntryNo;
        Archive."Transaction No." := TransactionNo;
        Archive."Posting Date" := PostingDate;
        Archive."Document No." := DocumentNo;
        Archive."Account No." := AccountNo;
        Archive.Description := CopyStr(Description, 1, MaxStrLen(Archive.Description));
        Archive.Amount := Amount;
        Archive."Loan No." := CopyStr(LoanNo, 1, MaxStrLen(Archive."Loan No."));
        Archive."Original Created By" := CreatedBy;
        DeletedCount += 1;
    end;
}
