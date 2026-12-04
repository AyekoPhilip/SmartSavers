report 50806 "Delete Smart Cash Lifecycle"
{
    ApplicationArea = All;
    Caption = 'Delete Smart Cash Lifecycle Entries';
    UsageCategory = Tasks;
    ProcessingOnly = true;
    Permissions = tabledata "G/L Entry" = rd,
                  tabledata "Cust. Ledger Entry" = rd,
                  tabledata "Detailed Cust. Ledg. Entry" = rd,
                  tabledata "Vendor Ledger Entry" = r,
                  tabledata "Bank Account Ledger Entry" = r,
                  tabledata "VAT Entry" = r;

    // PERMANENTLY deletes the Smart Cash lifecycle entries (30-day rollover interest, default penalty and
    // deposit recovery) with the document no. and posting date given on the request page.
    //
    // Safeguards:
    // - Administrators only (Status Change Permissions, function Administrator).
    // - Whole transactions only: every G/L entry, customer ledger entry and detailed entry of the posting
    //   goes together, so the G/L stays balanced. Reversals posted earlier for these entries go too.
    // - Refused when a transaction holds anything other than lifecycle entries, when an entry has been
    //   applied to another entry (unapply first), or when vendor, bank or VAT entries are involved.
    // - A copy of every deleted entry is kept in Smart Cash Deleted Entries.
    // The loan's lifecycle dates are cleared, so the Loan Default Lifecycle can post the correct amounts.

    dataset
    {
        dataitem(Loan; Loans)
        {
            RequestFilterFields = "No.", "Account No.";

            trigger OnPreDataItem()
            begin
                Loan.SetRange("Product Type", SmartCashMgt.SmartCashProductCode());
            end;

            trigger OnAfterGetRecord()
            var
                EntriesFound: Integer;
                LoanTouched: Boolean;
            begin
                if "Loan Account" = '' then
                    CurrReport.Skip();

                if DeleteRollover then begin
                    EntriesFound := CollectEntries(StrSubstNo(RolloverDescTok, "No."), RolloverTotal);
                    if EntriesFound > 0 then begin
                        RolloverCount += EntriesFound;
                        LoanTouched := true;
                        if "Rollover Date" = OriginalDate then
                            "Rollover Date" := 0D;
                    end;
                end;

                if DeletePenalty then begin
                    EntriesFound := CollectEntries(StrSubstNo(PenaltyDescTok, "No."), PenaltyTotal);
                    if EntriesFound > 0 then begin
                        PenaltyCount += EntriesFound;
                        LoanTouched := true;
                        if "Penalty Applied Date" = OriginalDate then begin
                            "Penalty Applied Date" := 0D;
                            if "Default Date" = OriginalDate then
                                "Default Date" := 0D;
                            "Facility Blacklist Until" := 0D;
                        end;
                    end;
                end;

                if DeleteRecovery then begin
                    EntriesFound := CollectEntries(StrSubstNo(RecoveryDescTok, "No."), RecoveryTotal);
                    if EntriesFound > 0 then begin
                        RecoveryCount += EntriesFound;
                        LoanTouched := true;
                    end;
                end;

                if LoanTouched then begin
                    Modify(true);
                    LoanCount += 1;
                end;
            end;
        }
    }

    requestpage
    {
        SaveValues = false;

        layout
        {
            area(Content)
            {
                group(Options)
                {
                    field(PostedDocNo; PostedDocNo)
                    {
                        ApplicationArea = All;
                        Caption = 'Document No.';
                        ToolTip = 'Specifies the document number of the posted lifecycle entries to delete. Choose the field to pick from the posted Smart Cash lifecycle entries. Leave it blank to delete every lifecycle entry posted on the posting date.';

                        trigger OnLookup(var Text: Text): Boolean
                        begin
                            exit(LookupPostedEntry(Text));
                        end;
                    }
                    field(OriginalDate; OriginalDate)
                    {
                        ApplicationArea = All;
                        Caption = 'Posting Date';
                        ToolTip = 'Specifies the posting date of the posted lifecycle entries to delete.';
                        ShowMandatory = true;

                        trigger OnValidate()
                        begin
                            SetDefaultDocNo();
                        end;
                    }
                    field(DeleteRollover; DeleteRollover)
                    {
                        ApplicationArea = All;
                        Caption = 'Delete Rollover Interest';
                        ToolTip = 'Specifies whether to delete the 30-day rollover interest entries and clear the loan''s Rollover Date.';
                    }
                    field(DeletePenalty; DeletePenalty)
                    {
                        ApplicationArea = All;
                        Caption = 'Delete Default Penalty';
                        ToolTip = 'Specifies whether to delete the default penalty entries and clear the loan''s penalty, default and blacklist dates.';
                    }
                    field(DeleteRecovery; DeleteRecovery)
                    {
                        ApplicationArea = All;
                        Caption = 'Delete Deposit Recovery';
                        ToolTip = 'Specifies whether to delete the recovery from share deposits, which puts the money back on the deposit accounts.';
                    }
                }
            }
        }

        trigger OnOpenPage()
        begin
            if OriginalDate = 0D then begin
                OriginalDate := CalcDate('<-1D>', Today());
                SetDefaultDocNo();
            end;
        end;
    }

    trigger OnInitReport()
    begin
        OriginalDate := CalcDate('<-1D>', Today());
        DeleteRollover := true;
        DeletePenalty := true;
        DeleteRecovery := true;
        SetDefaultDocNo();
    end;

    trigger OnPreReport()
    var
        DocMngt: Codeunit "Doc. Mngt";
    begin
        DocMngt.PermissionOnRecRestrict(CopyStr(UserId(), 1, 100));
        if OriginalDate = 0D then
            Error(NoDateErr);
        if not (DeleteRollover or DeletePenalty or DeleteRecovery) then
            Error(NothingSelectedErr);
    end;

    trigger OnPostReport()
    var
        TransactionNo: Integer;
    begin
        if Transactions.Count() = 0 then begin
            if GuiAllowed() then
                Message(NothingFoundMsg, DocNoText(), OriginalDate);
            exit;
        end;

        // Check everything before anything is deleted.
        foreach TransactionNo in Transactions do
            CheckTransaction(TransactionNo);

        if GuiAllowed() then
            if not Confirm(ConfirmQst, false, DocNoText(), OriginalDate, LoanCount, Transactions.Count(),
                RolloverCount, RolloverTotal, PenaltyCount, PenaltyTotal, RecoveryCount, RecoveryTotal)
            then
                Error(''); // Rolls back the loan date changes; nothing is deleted.

        foreach TransactionNo in Transactions do
            DeleteTransaction(TransactionNo);

        if GuiAllowed() then
            Message(DoneMsg, DocNoText(), OriginalDate, LoanCount, RolloverTotal, PenaltyTotal, RecoveryTotal, DeletedCount);
    end;

    var
        SmartCashMgt: Codeunit "Smart Cash Lifecycle Mgt.";
        Transactions: List of [Integer];
        OriginalDate: Date;
        PostedDocNo: Code[20];
        DeleteRollover: Boolean;
        DeletePenalty: Boolean;
        DeleteRecovery: Boolean;
        LoanCount: Integer;
        RolloverCount: Integer;
        PenaltyCount: Integer;
        RecoveryCount: Integer;
        DeletedCount: Integer;
        RolloverTotal: Decimal;
        PenaltyTotal: Decimal;
        RecoveryTotal: Decimal;
        // Must match the descriptions the Loan Default Lifecycle report posts.
        RolloverDescTok: Label '30 day rollover interest - %1', Locked = true;
        PenaltyDescTok: Label 'Default penalty - %1', Locked = true;
        RecoveryDescTok: Label 'Deposit recovery - %1', Locked = true;
        ReversedSuffixTok: Label ' (reversed)', Locked = true;
        LifecycleEntriesFilterTok: Label '30 day rollover interest - *|Default penalty - *|Deposit recovery - *', Locked = true;
        GLEntryTxt: Label 'G/L Entry', Locked = true;
        CustLedgerEntryTxt: Label 'Cust. Ledger Entry', Locked = true;
        DetailedEntryTxt: Label 'Detailed Cust. Ledg. Entry', Locked = true;
        AllDocumentsTxt: Label '(all documents)';
        NoDateErr: Label 'Enter the posting date of the entries to delete.';
        NothingSelectedErr: Label 'Choose at least one of rollover interest, default penalty or deposit recovery to delete.';
        NotLifecycleErr: Label 'Nothing was deleted. Transaction %1 also contains entry %2 (%3), which is not a Smart Cash lifecycle entry.', Comment = '%1 = transaction no., %2 = entry no., %3 = description';
        AppliedErr: Label 'Nothing was deleted. Ledger entry %1 (%2) has been applied to another entry. Unapply it first, then run this again.', Comment = '%1 = entry no., %2 = description';
        UnbalancedErr: Label 'Nothing was deleted. The G/L entries of transaction %1 do not balance (%2).', Comment = '%1 = transaction no., %2 = amount';
        OtherLedgerErr: Label 'Nothing was deleted. Transaction %1 has %2 entries, which this report does not delete.', Comment = '%1 = transaction no., %2 = table name';
        NothingFoundMsg: Label 'No Smart Cash lifecycle entries with document no. %1 posted on %2 were found.', Comment = '%1 = document no., %2 = date';
        ConfirmQst: Label 'PERMANENTLY DELETE the Smart Cash lifecycle entries with document no. %1 posted on %2?\\Loans: %3\Transactions: %4\Rollover interest: %5 entries, total %6\Default penalties: %7 entries, total %8\Deposit recoveries: %9 entries, total %10\\This cannot be undone. A copy of every deleted entry is kept in Smart Cash Deleted Entries.', Comment = '%1 = document no., %2 = date, %3 = loans, %4 = transactions, %5/%7/%9 = entry counts, %6/%8/%10 = totals';
        DoneMsg: Label 'Deleted the lifecycle entries with document no. %1 posted on %2 for %3 loan(s).\Rollover interest: %4\Default penalties: %5\Deposit recoveries: %6\Ledger entries deleted (all tables): %7\\To post the correct amounts, run Loan Default Lifecycle with As-at / Posting Date %2.', Comment = '%1 = document no., %2 = date, %3 = loans, %4/%5/%6 = totals, %7 = entry count';

    /// <summary>
    /// The lifecycle report posts with the posting date as its document no. (YYYYMMDD).
    /// </summary>
    local procedure SetDefaultDocNo()
    begin
        if OriginalDate <> 0D then
            PostedDocNo := Format(OriginalDate, 0, '<Year4><Month,2><Day,2>');
    end;

    local procedure DocNoText(): Text
    begin
        if PostedDocNo = '' then
            exit(AllDocumentsTxt);
        exit(PostedDocNo);
    end;

    /// <summary>
    /// Lets the user pick a posted Smart Cash lifecycle entry; its document no. and posting date fill the request page.
    /// </summary>
    local procedure LookupPostedEntry(var Text: Text): Boolean
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
    begin
        CustLedgerEntry.SetCurrentKey("Posting Date");
        CustLedgerEntry.Ascending(false);
        CustLedgerEntry.SetFilter(Description, LifecycleEntriesFilterTok);
        CustLedgerEntry.SetFilter("Loan No.", '<>%1', '');
        if OriginalDate <> 0D then begin
            CustLedgerEntry.SetRange("Posting Date", OriginalDate);
            if CustLedgerEntry.IsEmpty() then
                CustLedgerEntry.SetRange("Posting Date");
        end;
        if Page.RunModal(Page::"Customer Ledger Entries", CustLedgerEntry) <> Action::LookupOK then
            exit(false);
        PostedDocNo := CustLedgerEntry."Document No.";
        OriginalDate := CustLedgerEntry."Posting Date";
        Text := PostedDocNo;
        exit(true);
    end;

    /// <summary>
    /// Adds the transactions of the loan-account entries with exactly OriginalDescription (and of any reversal
    /// posted for them) to the list to delete. Returns the number of original entries and adds their amounts to Total.
    /// </summary>
    local procedure CollectEntries(OriginalDescription: Text[100]; var Total: Decimal): Integer
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
        ReversalEntry: Record "Cust. Ledger Entry";
        Found: Integer;
    begin
        CustLedgerEntry.SetRange("Customer No.", Loan."Loan Account");
        CustLedgerEntry.SetRange("Loan No.", Loan."No.");
        CustLedgerEntry.SetRange("Posting Date", OriginalDate);
        if PostedDocNo <> '' then
            CustLedgerEntry.SetRange("Document No.", PostedDocNo);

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

        // Reversals with the same document no. and date that were not linked to their original.
        if Found > 0 then begin
            CustLedgerEntry.SetRange(Description, CopyStr(OriginalDescription + ReversedSuffixTok, 1, 100));
            if CustLedgerEntry.FindSet() then
                repeat
                    AddTransaction(CustLedgerEntry."Transaction No.");
                until CustLedgerEntry.Next() = 0;
        end;
        exit(Found);
    end;

    local procedure AddTransaction(TransactionNo: Integer)
    begin
        if (TransactionNo <> 0) and not Transactions.Contains(TransactionNo) then
            Transactions.Add(TransactionNo);
    end;

    /// <summary>
    /// Errors (nothing deleted yet) unless the transaction holds only Smart Cash lifecycle customer entries,
    /// unapplied, with balanced G/L entries and no vendor, bank or VAT entries.
    /// </summary>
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

    /// <summary>
    /// Copies every detailed customer, customer and G/L entry of the transaction to Smart Cash Deleted Entries, then deletes them.
    /// </summary>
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
