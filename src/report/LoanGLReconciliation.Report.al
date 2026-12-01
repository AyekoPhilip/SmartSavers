namespace SaccoDB.SaccoDB;

using Microsoft.Sales.Receivables;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.GeneralLedger.Account;
using System.Utilities;
using System.IO;

// Compares the loan control accounts in the G/L with the loan sub-ledger (member loan entries), month by month.
// Each loan entry is assigned to the G/L account it should post to, using the same rule as posting
// (Product Factory.fnReceivablesAccount): Loan/Repayment -> "Loan Account (G/L)",
// Interest Due/Interest Paid -> "Receivable Account (G/L)".
report 90032 "Loan GL Reconciliation"
{
    ApplicationArea = All;
    Caption = 'Loan G/L vs Sub-ledger Reconciliation';
    UsageCategory = ReportsAndAnalysis;
    RDLCLayout = './src/report_layout/LoanGLReconciliation.rdl';

    dataset
    {
        dataitem(AccountLoop; Integer)
        {
            DataItemTableView = sorting(Number);
            column(CompanyName; CompanyProperty.DisplayName()) { }
            column(PeriodText; PeriodText) { }
            column(FilterText; FilterText) { }
            column(SectionName; SectionName) { }
            column(SectionSort; SectionOf[CurAcc]) { }
            column(AccountSort; AccountLoop.Number) { }
            column(GLAccNo; AccNos[CurAcc]) { }
            column(GLAccName; AccName) { }
            column(ProductList; Products[CurAcc]) { }
            column(GLOpening; GLOpening[CurAcc]) { }
            column(SubOpening; SubOpening[CurAcc]) { }
            column(OpeningVariance; GLOpening[CurAcc] - SubOpening[CurAcc]) { }
            dataitem(MonthLoop; Integer)
            {
                DataItemTableView = sorting(Number) where(Number = filter(1 .. 12));
                column(IsMonthRow; IsMonthRow) { }
                column(MonthNo; Number) { }
                column(MonthName; MonthName) { }
                column(GLDebit; GLDebit[CurAcc, Number]) { }
                column(GLCredit; GLCredit[CurAcc, Number]) { }
                column(SubDebit; SubDebit[CurAcc, Number]) { }
                column(SubCredit; SubCredit[CurAcc, Number]) { }
                column(MovementVariance; (GLDebit[CurAcc, Number] - GLCredit[CurAcc, Number]) - (SubDebit[CurAcc, Number] - SubCredit[CurAcc, Number])) { }
                column(GLBalance; GLBal[CurAcc, Number]) { }
                column(SubBalance; SubBal[CurAcc, Number]) { }
                column(BalanceVariance; GLBal[CurAcc, Number] - SubBal[CurAcc, Number]) { }
                column(GLOpenForTotal; GLOpenForTotal) { }
                column(SubOpenForTotal; SubOpenForTotal) { }

                trigger OnAfterGetRecord()
                begin
                    IsMonthRow := 1;
                    MonthName := Format(MonthStart[Number], 0, '<Month Text,3> <Year4>');
                    if Number = 1 then begin
                        GLOpenForTotal := GLOpening[CurAcc];
                        SubOpenForTotal := SubOpening[CurAcc];
                    end else begin
                        GLOpenForTotal := 0;
                        SubOpenForTotal := 0;
                    end;
                end;
            }

            trigger OnPreDataItem()
            begin
                SetRange(Number, 1, AccCount);
            end;

            trigger OnAfterGetRecord()
            begin
                CurAcc := AccOrder[Number];
                SectionName := GetSectionName(SectionOf[CurAcc]);
                AccName := '';
                if GLAccount.Get(AccNos[CurAcc]) then
                    AccName := GLAccount.Name;
            end;
        }
        dataitem(DetailLoop; Integer)
        {
            DataItemTableView = sorting(Number);
            column(IsDetailRow; IsDetailRow) { }
            column(DetSort; DetSort) { }
            column(DetAccount; DetAccount) { }
            column(DetDate; Format(DetDate, 0, '<Day,2>/<Month,2>/<Year4>')) { }
            column(DetDateSort; DetDate) { }
            column(DetDocNo; DetDocNo) { }
            column(DetTransNo; DetTransNo) { }
            column(DetLoanNo; DetLoanNo) { }
            column(DetDescription; DetDescription) { }
            column(DetGLAmount; DetGLAmount) { }
            column(DetSubAmount; DetSubAmount) { }
            column(DetDifference; DetGLAmount - DetSubAmount) { }
            column(DetReason; DetReason) { }

            trigger OnPreDataItem()
            begin
                if not ShowDetails then
                    CurrReport.Break();
                SetRange(Number, 1, DetailRows.Count());
            end;

            trigger OnAfterGetRecord()
            begin
                LoadDetail(DetailRows.Get(Number));
                IsDetailRow := 1;
            end;
        }
    }
    requestpage
    {
        SaveValues = true;
        layout
        {
            area(Content)
            {
                group(Options)
                {
                    Caption = 'Options';
                    field(StartDateField; StartDate)
                    {
                        ApplicationArea = All;
                        Caption = 'Start Date';
                        ToolTip = 'Specifies the first day of the first month to reconcile, for example 01/01/2026. The report covers 12 months from this date.';
                    }
                    field(GLAccFilterField; GLAccFilter)
                    {
                        ApplicationArea = All;
                        Caption = 'G/L Account Filter';
                        ToolTip = 'Specifies which loan control accounts to reconcile. Leave blank to include every Loan Account (G/L) and Receivable Account (G/L) set up on the loan products.';

                        trigger OnLookup(var Text: Text): Boolean
                        var
                            GLAccList: Page "G/L Account List";
                        begin
                            GLAccList.LookupMode(true);
                            if GLAccList.RunModal() = Action::LookupOK then begin
                                Text := GLAccList.GetSelectionFilter();
                                exit(true);
                            end;
                            exit(false);
                        end;
                    }
                    field(BranchFilterField; BranchFilter)
                    {
                        ApplicationArea = All;
                        Caption = 'Branch Filter (Global Dimension 2)';
                        ToolTip = 'Specifies a branch filter. It is applied to both the G/L entries and the loan entries.';
                    }
                    field(ShowDetailsField; ShowDetails)
                    {
                        ApplicationArea = All;
                        Caption = 'Show Variance Details';
                        ToolTip = 'Specifies that the report also lists the transactions where the G/L and the loan sub-ledger differ.';
                    }
                    field(ExportToExcelField; ExportToExcel)
                    {
                        ApplicationArea = All;
                        Caption = 'Export to Excel';
                        ToolTip = 'Specifies that the reconciliation is also downloaded as an Excel workbook.';
                    }
                }
            }
        }

        trigger OnOpenPage()
        begin
            if StartDate = 0D then
                StartDate := DMY2Date(1, 1, Date2DMY(WorkDate(), 3));
        end;
    }

    trigger OnInitReport()
    begin
        ShowDetails := true;
    end;

    trigger OnPreReport()
    var
        i: Integer;
    begin
        if StartDate = 0D then
            Error(StartDateMissingErr);
        if Date2DMY(StartDate, 1) <> 1 then
            Error(StartDateNotFirstErr, StartDate);

        for i := 1 to 12 do
            MonthStart[i] := CalcDate(StrSubstNo('<%1M>', i - 1), StartDate);
        EndDate := CalcDate('<12M-1D>', StartDate);
        PeriodText := StrSubstNo(PeriodLbl, Format(StartDate, 0, '<Day,2>/<Month,2>/<Year4>'), Format(EndDate, 0, '<Day,2>/<Month,2>/<Year4>'));
        FilterText := '';
        if GLAccFilter <> '' then
            FilterText := StrSubstNo(GLAccFilterLbl, GLAccFilter);
        if BranchFilter <> '' then begin
            if FilterText <> '' then
                FilterText += '    ';
            FilterText += StrSubstNo(BranchFilterLbl, BranchFilter);
        end;

        BuildAccountList();
        CalcSubledgerOpening();
        CalcSubledgerPeriod();
        CalcGLSide();
        CalcBalances();
        SortAccounts();
        CollectDetailRows();
    end;

    trigger OnPostReport()
    begin
        if ExportToExcel then
            ExportExcel();
    end;

    // ---------------------------------------------------------------- accounts

    local procedure BuildAccountList()
    var
        ProductFactory: Record "Product Factory";
    begin
        ProductFactory.SetRange("Product Class", ProductFactory."Product Class"::Loan);
        ProductFactory.SetLoadFields("Product ID", "Loan Account (G/L)", "Receivable Account (G/L)");
        if ProductFactory.FindSet() then
            repeat
                if ProductFactory."Loan Account (G/L)" <> '' then
                    if AccountAllowed(ProductFactory."Loan Account (G/L)") then
                        RegisterAccount(ProductFactory."Loan Account (G/L)", 1, ProductFactory."Product ID");
                if ProductFactory."Receivable Account (G/L)" <> '' then
                    if AccountAllowed(ProductFactory."Receivable Account (G/L)") then
                        RegisterAccount(ProductFactory."Receivable Account (G/L)", 2, ProductFactory."Product ID");
            until ProductFactory.Next() = 0;
    end;

    // Section: 1 = Principal, 2 = Interest, 3 = account used for both
    local procedure RegisterAccount(AccNo: Code[20]; Section: Integer; ProductID: Code[20]): Integer
    var
        i: Integer;
    begin
        if AccIndex.Get(AccNo, i) then begin
            if SectionOf[i] <> Section then
                SectionOf[i] := 3;
            if StrPos(', ' + Products[i] + ', ', ', ' + ProductID + ', ') = 0 then
                Products[i] += ', ' + ProductID;
            exit(i);
        end;
        AccCount += 1;
        if AccCount > ArrayLen(AccNos) then
            Error(TooManyAccountsErr, ArrayLen(AccNos));
        AccIndex.Add(AccNo, AccCount);
        AccNos[AccCount] := AccNo;
        SectionOf[AccCount] := Section;
        Products[AccCount] := ProductID;
        exit(AccCount);
    end;

    local procedure AccountAllowed(AccNo: Code[20]): Boolean
    var
        GLAcc: Record "G/L Account";
        Allowed: Boolean;
    begin
        if GLAccFilter = '' then
            exit(true);
        if AllowedCache.Get(AccNo, Allowed) then
            exit(Allowed);
        GLAcc.FilterGroup(2);
        GLAcc.SetFilter("No.", GLAccFilter);
        GLAcc.FilterGroup(0);
        GLAcc.SetRange("No.", AccNo);
        Allowed := not GLAcc.IsEmpty();
        AllowedCache.Add(AccNo, Allowed);
        exit(Allowed);
    end;

    // Finds the G/L account a loan entry posts to.
    // Returns 1 = mapped (AccIdx set), 0 = account excluded by the G/L account filter, -1 = cannot be mapped (Reason set)
    local procedure MapEntry(LoanNo: Code[50]; TransType: Enum "LoanTransactionType"; var AccIdx: Integer; var Reason: Text): Integer
    var
        ProductFactory: Record "Product Factory";
        ProductID: Code[20];
        AccNo: Code[20];
        Section: Integer;
    begin
        AccIdx := 0;
        Reason := '';
        if LoanNo = '' then begin
            Reason := NoLoanNoReasonLbl;
            exit(-1);
        end;
        ProductID := GetLoanProduct(LoanNo);
        if ProductID = '' then begin
            Reason := StrSubstNo(LoanNotFoundReasonLbl, LoanNo);
            exit(-1);
        end;
        ProductFactory.SetLoadFields("Loan Account (G/L)", "Receivable Account (G/L)");
        if not ProductFactory.Get(ProductID) then begin
            Reason := StrSubstNo(ProductNotFoundReasonLbl, ProductID);
            exit(-1);
        end;
        if TransType in [TransType::Loan, TransType::Repayment] then begin
            AccNo := ProductFactory."Loan Account (G/L)";
            Section := 1;
            if AccNo = '' then
                Reason := StrSubstNo(NoAccountReasonLbl, ProductID, ProductFactory.FieldCaption("Loan Account (G/L)"));
        end else begin
            AccNo := ProductFactory."Receivable Account (G/L)";
            Section := 2;
            if AccNo = '' then
                Reason := StrSubstNo(NoAccountReasonLbl, ProductID, ProductFactory.FieldCaption("Receivable Account (G/L)"));
        end;
        if AccNo = '' then
            exit(-1);
        if not AccountAllowed(AccNo) then
            exit(0);
        AccIdx := RegisterAccount(AccNo, Section, ProductID);
        exit(1);
    end;

    local procedure GetLoanProduct(LoanNo: Code[50]): Code[20]
    var
        Loan: Record Loans;
        ProductID: Code[20];
    begin
        if LoanProductCache.Get(LoanNo, ProductID) then
            exit(ProductID);
        ProductID := '';
        if StrLen(LoanNo) <= MaxStrLen(Loan."No.") then begin
            Loan.SetLoadFields("Product Type");
            if Loan.Get(LoanNo) then
                ProductID := Loan."Product Type";
        end;
        LoanProductCache.Add(LoanNo, ProductID);
        exit(ProductID);
    end;

    // ---------------------------------------------------------------- sub-ledger side

    local procedure CalcSubledgerOpening()
    var
        DetCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        SubBalances: Query "Loan Sub-ledger Balances";
        AccIdx: Integer;
        Reason: Text;
    begin
        SubBalances.SetFilter(PostingDate, '..%1', ClosingDate(StartDate - 1));
        SubBalances.SetRange(EntryType, DetCustLedgEntry."Entry Type"::"Initial Entry");
        SubBalances.SetFilter(TransactionType, '%1|%2|%3|%4',
            DetCustLedgEntry."Transaction Type"::Loan, DetCustLedgEntry."Transaction Type"::Repayment,
            DetCustLedgEntry."Transaction Type"::"Interest Due", DetCustLedgEntry."Transaction Type"::"Interest Paid");
        if BranchFilter <> '' then
            SubBalances.SetFilter(GlobalDim2, BranchFilter);
        SubBalances.Open();
        while SubBalances.Read() do
            if SubBalances.AmountLCY <> 0 then
                case MapEntry(SubBalances.LoanNo, SubBalances.TransactionType, AccIdx, Reason) of
                    1:
                        SubOpening[AccIdx] += SubBalances.AmountLCY;
                    -1:
                        AddUnmappedLine(StartDate - 1, OpeningDocLbl, 0, SubBalances.LoanNo,
                            StrSubstNo(OpeningDescLbl, SubBalances.TransactionType), SubBalances.AmountLCY, Reason);
                end;
        SubBalances.Close();
    end;

    local procedure CalcSubledgerPeriod()
    var
        DetCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        AccIdx: Integer;
        MonthIdx: Integer;
        Reason: Text;
    begin
        DetCustLedgEntry.SetCurrentKey("Posting Date");
        DetCustLedgEntry.SetRange("Posting Date", StartDate, ClosingDate(EndDate));
        DetCustLedgEntry.SetRange("Entry Type", DetCustLedgEntry."Entry Type"::"Initial Entry");
        DetCustLedgEntry.SetFilter("Transaction Type", '%1|%2|%3|%4',
            DetCustLedgEntry."Transaction Type"::Loan, DetCustLedgEntry."Transaction Type"::Repayment,
            DetCustLedgEntry."Transaction Type"::"Interest Due", DetCustLedgEntry."Transaction Type"::"Interest Paid");
        if BranchFilter <> '' then
            DetCustLedgEntry.SetFilter("Initial Entry Global Dim. 2", BranchFilter);
        DetCustLedgEntry.SetLoadFields("Posting Date", "Loan No.", "Transaction Type", "Amount (LCY)",
            "Debit Amount (LCY)", "Credit Amount (LCY)", "Transaction No.", "Document No.");
        if DetCustLedgEntry.FindSet() then
            repeat
                case MapEntry(DetCustLedgEntry."Loan No.", DetCustLedgEntry."Transaction Type", AccIdx, Reason) of
                    1:
                        begin
                            MonthIdx := MonthIndex(DetCustLedgEntry."Posting Date");
                            SubDebit[AccIdx, MonthIdx] += DetCustLedgEntry."Debit Amount (LCY)";
                            SubCredit[AccIdx, MonthIdx] += DetCustLedgEntry."Credit Amount (LCY)";
                            AddTransaction(AccIdx, DetCustLedgEntry."Transaction No.", DetCustLedgEntry."Posting Date",
                                DetCustLedgEntry."Document No.", Format(DetCustLedgEntry."Transaction Type"), DetCustLedgEntry."Loan No.", 0, DetCustLedgEntry."Amount (LCY)");
                        end;
                    -1:
                        AddUnmappedLine(DetCustLedgEntry."Posting Date", DetCustLedgEntry."Document No.",
                            DetCustLedgEntry."Transaction No.", DetCustLedgEntry."Loan No.",
                            Format(DetCustLedgEntry."Transaction Type"), DetCustLedgEntry."Amount (LCY)", Reason);
                end;
            until DetCustLedgEntry.Next() = 0;
    end;

    // ---------------------------------------------------------------- G/L side

    local procedure CalcGLSide()
    var
        GLEntry: Record "G/L Entry";
        a: Integer;
        MonthIdx: Integer;
    begin
        for a := 1 to AccCount do begin
            GLEntry.Reset();
            GLEntry.SetCurrentKey("G/L Account No.", "Posting Date");
            GLEntry.SetRange("G/L Account No.", AccNos[a]);
            if BranchFilter <> '' then
                GLEntry.SetFilter("Global Dimension 2 Code", BranchFilter);
            GLEntry.SetFilter("Posting Date", '..%1', ClosingDate(StartDate - 1));
            GLEntry.CalcSums(Amount);
            GLOpening[a] := GLEntry.Amount;

            GLEntry.SetRange("Posting Date", StartDate, ClosingDate(EndDate));
            GLEntry.SetLoadFields("Posting Date", Amount, "Debit Amount", "Credit Amount", "Transaction No.", "Document No.", Description);
            if GLEntry.FindSet() then
                repeat
                    MonthIdx := MonthIndex(GLEntry."Posting Date");
                    GLDebit[a, MonthIdx] += GLEntry."Debit Amount";
                    GLCredit[a, MonthIdx] += GLEntry."Credit Amount";
                    AddTransaction(a, GLEntry."Transaction No.", GLEntry."Posting Date", GLEntry."Document No.",
                        GLEntry.Description, '', GLEntry.Amount, 0);
                until GLEntry.Next() = 0;
        end;
    end;

    local procedure CalcBalances()
    var
        a: Integer;
        m: Integer;
        RunGL: Decimal;
        RunSub: Decimal;
    begin
        for a := 1 to AccCount do begin
            RunGL := GLOpening[a];
            RunSub := SubOpening[a];
            for m := 1 to 12 do begin
                RunGL += GLDebit[a, m] - GLCredit[a, m];
                RunSub += SubDebit[a, m] - SubCredit[a, m];
                GLBal[a, m] := RunGL;
                SubBal[a, m] := RunSub;
            end;
        end;
    end;

    // Print order: principal accounts first, then interest, then shared; by account no. within each
    local procedure SortAccounts()
    var
        i: Integer;
        j: Integer;
        Tmp: Integer;
    begin
        for i := 1 to AccCount do
            AccOrder[i] := i;
        for i := 2 to AccCount do begin
            Tmp := AccOrder[i];
            j := i - 1;
            while (j >= 1) and AccountBefore(Tmp, AccOrder[j]) do begin
                AccOrder[j + 1] := AccOrder[j];
                j -= 1;
            end;
            AccOrder[j + 1] := Tmp;
        end;
        for i := 1 to AccCount do
            AccPosition[AccOrder[i]] := i;
    end;

    local procedure AccountBefore(x: Integer; y: Integer): Boolean
    begin
        if SectionOf[x] <> SectionOf[y] then
            exit(SectionOf[x] < SectionOf[y]);
        exit(AccNos[x] < AccNos[y]);
    end;

    // ---------------------------------------------------------------- variance details

    // One line per G/L account and transaction; the G/L amount and the sub-ledger amount are added up
    // separately, and only lines where they differ are printed.
    local procedure AddTransaction(AccIdx: Integer; TransNo: Integer; PostingDate: Date; DocNo: Code[20]; Descr: Text; LoanNo: Code[50]; GLAmount: Decimal; SubAmount: Decimal)
    var
        TransKey: Text;
        d: Integer;
    begin
        TransKey := Format(AccIdx) + '|' + Format(TransNo);
        if not TransIndex.Get(TransKey, d) then begin
            DAcc.Add(AccIdx);
            DTrans.Add(TransNo);
            DDate.Add(PostingDate);
            DDoc.Add(DocNo);
            DDesc.Add(Descr);
            DLoan.Add(LoanNo);
            DGL.Add(GLAmount);
            DSub.Add(SubAmount);
            DReason.Add('');
            d := DAcc.Count();
            TransIndex.Add(TransKey, d);
            exit;
        end;
        DGL.Set(d, DGL.Get(d) + GLAmount);
        DSub.Set(d, DSub.Get(d) + SubAmount);
        // the G/L entry description is preferred over the loan transaction type
        if (Descr <> '') and ((DDesc.Get(d) = '') or (GLAmount <> 0)) then
            DDesc.Set(d, Descr);
        if LoanNo <> '' then
            if DLoan.Get(d) = '' then
                DLoan.Set(d, LoanNo)
            else
                if DLoan.Get(d) <> LoanNo then
                    DLoan.Set(d, SeveralLoansLbl);
    end;

    local procedure AddUnmappedLine(PostingDate: Date; DocNo: Code[20]; TransNo: Integer; LoanNo: Code[50]; Descr: Text; SubAmount: Decimal; Reason: Text)
    begin
        DAcc.Add(0);
        DTrans.Add(TransNo);
        DDate.Add(PostingDate);
        DDoc.Add(DocNo);
        DDesc.Add(Descr);
        DLoan.Add(LoanNo);
        DGL.Add(0);
        DSub.Add(SubAmount);
        DReason.Add(Reason);
    end;

    local procedure CollectDetailRows()
    var
        d: Integer;
    begin
        Clear(DetailRows);
        for d := 1 to DAcc.Count() do
            if (DAcc.Get(d) = 0) or (Abs(DGL.Get(d) - DSub.Get(d)) >= 0.005) then
                DetailRows.Add(d);
    end;

    local procedure LoadDetail(d: Integer)
    var
        AccIdx: Integer;
    begin
        AccIdx := DAcc.Get(d);
        DetDate := DDate.Get(d);
        DetDocNo := DDoc.Get(d);
        DetTransNo := DTrans.Get(d);
        DetLoanNo := DLoan.Get(d);
        DetDescription := DDesc.Get(d);
        DetGLAmount := DGL.Get(d);
        DetSubAmount := DSub.Get(d);
        if AccIdx = 0 then begin
            DetSort := 9999;
            DetAccount := NotMappedLbl;
            DetReason := DReason.Get(d);
            exit;
        end;
        DetSort := AccPosition[AccIdx];
        DetAccount := AccNos[AccIdx];
        if GLAccount.Get(AccNos[AccIdx]) then
            DetAccount += ' ' + GLAccount.Name;
        if DetSubAmount = 0 then
            DetReason := GLOnlyReasonLbl
        else
            if DetGLAmount = 0 then
                DetReason := SubOnlyReasonLbl
            else
                DetReason := AmountsDifferReasonLbl;
    end;

    // ---------------------------------------------------------------- Excel

    local procedure ExportExcel()
    var
        i: Integer;
        a: Integer;
        m: Integer;
        d: Integer;
    begin
        TempExcelBuffer.Reset();
        TempExcelBuffer.DeleteAll();
        AddExcelTitle();
        TempExcelBuffer.NewRow();
        AddText('Section', true);
        AddText('G/L Account', true);
        AddText('Account Name', true);
        AddText('Products', true);
        AddText('Month', true);
        AddText('G/L Debit', true);
        AddText('G/L Credit', true);
        AddText('Sub-ledger Debit', true);
        AddText('Sub-ledger Credit', true);
        AddText('Movement Variance', true);
        AddText('G/L Balance', true);
        AddText('Sub-ledger Balance', true);
        AddText('Balance Variance', true);
        for i := 1 to AccCount do begin
            a := AccOrder[i];
            AccName := '';
            if GLAccount.Get(AccNos[a]) then
                AccName := GLAccount.Name;
            AddExcelAccountCells(a);
            AddText('Opening', false);
            for m := 1 to 5 do
                AddText('', false);
            AddAmount(GLOpening[a], false);
            AddAmount(SubOpening[a], false);
            AddAmount(GLOpening[a] - SubOpening[a], false);
            for m := 1 to 12 do begin
                AddExcelAccountCells(a);
                AddText(Format(MonthStart[m], 0, '<Month Text,3> <Year4>'), false);
                AddAmount(GLDebit[a, m], false);
                AddAmount(GLCredit[a, m], false);
                AddAmount(SubDebit[a, m], false);
                AddAmount(SubCredit[a, m], false);
                AddAmount((GLDebit[a, m] - GLCredit[a, m]) - (SubDebit[a, m] - SubCredit[a, m]), false);
                AddAmount(GLBal[a, m], false);
                AddAmount(SubBal[a, m], false);
                AddAmount(GLBal[a, m] - SubBal[a, m], false);
            end;
        end;
        TempExcelBuffer.CreateNewBook(ReconSheetLbl);
        TempExcelBuffer.WriteSheet(ReportTitleLbl, CompanyName(), UserId());

        if ShowDetails then begin
            TempExcelBuffer.DeleteAll();
            AddExcelTitle();
            TempExcelBuffer.NewRow();
            AddText('G/L Account', true);
            AddText('Posting Date', true);
            AddText('Document No.', true);
            AddText('Transaction No.', true);
            AddText('Loan No.', true);
            AddText('Description', true);
            AddText('G/L Amount', true);
            AddText('Sub-ledger Amount', true);
            AddText('Difference', true);
            AddText('Reason', true);
            foreach d in DetailRows do begin
                LoadDetail(d);
                TempExcelBuffer.NewRow();
                AddText(DetAccount, false);
                TempExcelBuffer.AddColumn(DetDate, false, '', false, false, false, '', TempExcelBuffer."Cell Type"::Date);
                AddText(DetDocNo, false);
                AddText(Format(DetTransNo), false);
                AddText(DetLoanNo, false);
                AddText(DetDescription, false);
                AddAmount(DetGLAmount, false);
                AddAmount(DetSubAmount, false);
                AddAmount(DetGLAmount - DetSubAmount, false);
                AddText(DetReason, false);
            end;
            TempExcelBuffer.SelectOrAddSheet(DetailSheetLbl);
            TempExcelBuffer.WriteSheet(ReportTitleLbl, CompanyName(), UserId());
        end;

        TempExcelBuffer.CloseBook();
        TempExcelBuffer.SetFriendlyFilename(StrSubstNo('%1 %2', ReportTitleLbl, Format(StartDate, 0, '<Year4>-<Month,2>')));
        TempExcelBuffer.OpenExcel();
    end;

    local procedure AddExcelTitle()
    begin
        TempExcelBuffer.NewRow();
        AddText(CompanyProperty.DisplayName(), true);
        TempExcelBuffer.NewRow();
        AddText(StrSubstNo('%1 - %2', ReportTitleLbl, PeriodText), true);
        if FilterText <> '' then begin
            TempExcelBuffer.NewRow();
            AddText(FilterText, false);
        end;
        TempExcelBuffer.NewRow();
    end;

    local procedure AddExcelAccountCells(a: Integer)
    begin
        TempExcelBuffer.NewRow();
        AddText(GetSectionName(SectionOf[a]), false);
        AddText(AccNos[a], false);
        AddText(AccName, false);
        AddText(Products[a], false);
    end;

    local procedure AddText(Value: Text; Bold: Boolean)
    begin
        TempExcelBuffer.AddColumn(Value, false, '', Bold, false, false, '', TempExcelBuffer."Cell Type"::Text);
    end;

    local procedure AddAmount(Value: Decimal; Bold: Boolean)
    begin
        TempExcelBuffer.AddColumn(Value, false, '', Bold, false, false, '#,##0.00', TempExcelBuffer."Cell Type"::Number);
    end;

    // ---------------------------------------------------------------- helpers

    local procedure GetSectionName(Section: Integer): Text
    begin
        case Section of
            1:
                exit(PrincipalLbl);
            2:
                exit(InterestLbl);
            else
                exit(BothLbl);
        end;
    end;

    local procedure MonthIndex(EntryDate: Date): Integer
    begin
        EntryDate := NormalDate(EntryDate);
        exit((Date2DMY(EntryDate, 3) - Date2DMY(StartDate, 3)) * 12 + Date2DMY(EntryDate, 2) - Date2DMY(StartDate, 2) + 1);
    end;

    var
        GLAccount: Record "G/L Account";
        TempExcelBuffer: Record "Excel Buffer" temporary;
        StartDate: Date;
        EndDate: Date;
        MonthStart: array[12] of Date;
        GLAccFilter: Text;
        BranchFilter: Text;
        ShowDetails: Boolean;
        ExportToExcel: Boolean;
        PeriodText: Text;
        FilterText: Text;
        // accounts (index = order found; AccOrder gives print order)
        AccCount: Integer;
        AccIndex: Dictionary of [Code[20], Integer];
        AllowedCache: Dictionary of [Code[20], Boolean];
        LoanProductCache: Dictionary of [Code[50], Code[20]];
        AccNos: array[200] of Code[20];
        SectionOf: array[200] of Integer;
        Products: array[200] of Text;
        AccOrder: array[200] of Integer;
        AccPosition: array[200] of Integer;
        GLOpening: array[200] of Decimal;
        SubOpening: array[200] of Decimal;
        GLDebit: array[200, 12] of Decimal;
        GLCredit: array[200, 12] of Decimal;
        SubDebit: array[200, 12] of Decimal;
        SubCredit: array[200, 12] of Decimal;
        GLBal: array[200, 12] of Decimal;
        SubBal: array[200, 12] of Decimal;
        // transactions (for variance details)
        TransIndex: Dictionary of [Text, Integer];
        DAcc: List of [Integer];
        DTrans: List of [Integer];
        DDate: List of [Date];
        DDoc: List of [Code[20]];
        DDesc: List of [Text];
        DLoan: List of [Code[50]];
        DGL: List of [Decimal];
        DSub: List of [Decimal];
        DReason: List of [Text];
        DetailRows: List of [Integer];
        // current dataset row
        CurAcc: Integer;
        AccName: Text;
        SectionName: Text;
        MonthName: Text[30];
        IsMonthRow: Integer;
        GLOpenForTotal: Decimal;
        SubOpenForTotal: Decimal;
        IsDetailRow: Integer;
        DetSort: Integer;
        DetAccount: Text;
        DetDate: Date;
        DetDocNo: Code[20];
        DetTransNo: Integer;
        DetLoanNo: Code[50];
        DetDescription: Text;
        DetGLAmount: Decimal;
        DetSubAmount: Decimal;
        DetReason: Text;
        ReportTitleLbl: Label 'Loan GL vs Sub-ledger Reconciliation';
        ReconSheetLbl: Label 'Reconciliation';
        DetailSheetLbl: Label 'Variance Details';
        PeriodLbl: Label 'Period: %1 to %2', Comment = '%1 = start date, %2 = end date';
        GLAccFilterLbl: Label 'G/L Accounts: %1', Comment = '%1 = filter';
        BranchFilterLbl: Label 'Branch: %1', Comment = '%1 = filter';
        PrincipalLbl: Label 'Principal';
        InterestLbl: Label 'Interest';
        BothLbl: Label 'Principal & Interest';
        NotMappedLbl: Label 'Not mapped to a G/L account';
        SeveralLoansLbl: Label '(several)';
        OpeningDocLbl: Label 'OPENING';
        OpeningDescLbl: Label 'Balance before period - %1', Comment = '%1 = transaction type';
        GLOnlyReasonLbl: Label 'In G/L only - no loan entry';
        SubOnlyReasonLbl: Label 'Loan entry only - not in this G/L account';
        AmountsDifferReasonLbl: Label 'G/L and loan amounts differ';
        NoLoanNoReasonLbl: Label 'Loan entry has no loan number';
        LoanNotFoundReasonLbl: Label 'Loan %1 not found or has no product', Comment = '%1 = loan no.';
        ProductNotFoundReasonLbl: Label 'Product %1 not found', Comment = '%1 = product';
        NoAccountReasonLbl: Label 'Product %1 has no %2', Comment = '%1 = product, %2 = field caption';
        TooManyAccountsErr: Label 'More than %1 loan G/L accounts were found. Use the G/L Account Filter to reconcile fewer accounts at a time.', Comment = '%1 = maximum';
        StartDateMissingErr: Label 'Please enter a Start Date, for example 01/01/2026.';
        StartDateNotFirstErr: Label 'The Start Date %1 must be the first day of a month, for example 01/01/2026.', Comment = '%1 = start date';
}
