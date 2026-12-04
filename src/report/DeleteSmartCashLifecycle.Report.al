report 50806 "Delete Smart Cash Lifecycle"
{
    ApplicationArea = All;
    Caption = 'Delete Smart Cash Lifecycle Entries';
    UsageCategory = Tasks;
    ProcessingOnly = true;
    Permissions = tabledata "Cust. Ledger Entry" = r;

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
                    EntriesFound := Deletion.CollectEntries(Loan, OriginalDate, OriginalDate, PostedDocNo, Deletion.RolloverDescription("No."), RolloverTotal);
                    if EntriesFound > 0 then begin
                        RolloverCount += EntriesFound;
                        LoanTouched := true;
                        if "Rollover Date" = OriginalDate then
                            "Rollover Date" := 0D;
                    end;
                end;

                if DeletePenalty then begin
                    EntriesFound := Deletion.CollectEntries(Loan, OriginalDate, OriginalDate, PostedDocNo, Deletion.PenaltyDescription("No."), PenaltyTotal);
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
                    EntriesFound := Deletion.CollectEntries(Loan, OriginalDate, OriginalDate, PostedDocNo, Deletion.RecoveryDescription("No."), RecoveryTotal);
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
    begin
        if Deletion.TransactionCount() = 0 then begin
            if GuiAllowed() then
                Message(NothingFoundMsg, DocNoText(), OriginalDate);
            exit;
        end;

        // Check everything before anything is deleted.
        Deletion.CheckTransactions();

        if GuiAllowed() then
            if not Confirm(ConfirmQst, false, DocNoText(), OriginalDate, LoanCount, Deletion.TransactionCount(),
                RolloverCount, RolloverTotal, PenaltyCount, PenaltyTotal, RecoveryCount, RecoveryTotal)
            then
                Error(''); // Rolls back the loan date changes; nothing is deleted.

        DeletedCount := Deletion.DeleteTransactions();

        if GuiAllowed() then
            Message(DoneMsg, DocNoText(), OriginalDate, LoanCount, RolloverTotal, PenaltyTotal, RecoveryTotal, DeletedCount);
    end;

    var
        SmartCashMgt: Codeunit "Smart Cash Lifecycle Mgt.";
        Deletion: Codeunit "Smart Cash Entry Deletion";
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
        AllDocumentsTxt: Label '(all documents)';
        NoDateErr: Label 'Enter the posting date of the entries to delete.';
        NothingSelectedErr: Label 'Choose at least one of rollover interest, default penalty or deposit recovery to delete.';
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
        CustLedgerEntry.SetFilter(Description, Deletion.LifecycleEntriesFilter());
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
}
