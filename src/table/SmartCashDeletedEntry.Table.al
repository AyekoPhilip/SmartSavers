table 50802 "Smart Cash Deleted Entry"
{
    Caption = 'Smart Cash Deleted Entry';
    DataClassification = CustomerContent;
    DrillDownPageId = "Smart Cash Deleted Entries";
    LookupPageId = "Smart Cash Deleted Entries";

    // A copy of every ledger entry the Delete Smart Cash Lifecycle report deleted, kept as the audit trail.

    fields
    {
        field(1; "Entry No."; Integer)
        {
            Caption = 'Entry No.';
            AutoIncrement = true;
        }
        field(2; "Deleted At"; DateTime)
        {
            Caption = 'Deleted At';
        }
        field(3; "Deleted By"; Code[50])
        {
            Caption = 'Deleted By';
            DataClassification = EndUserIdentifiableInformation;
        }
        field(4; "Source Table"; Text[30])
        {
            Caption = 'Source Table';
        }
        field(5; "Original Entry No."; Integer)
        {
            Caption = 'Original Entry No.';
        }
        field(6; "Transaction No."; Integer)
        {
            Caption = 'Transaction No.';
        }
        field(7; "Posting Date"; Date)
        {
            Caption = 'Posting Date';
        }
        field(8; "Document No."; Code[20])
        {
            Caption = 'Document No.';
        }
        field(9; "Account No."; Code[20])
        {
            Caption = 'Account No.';
        }
        field(10; Description; Text[100])
        {
            Caption = 'Description';
        }
        field(11; Amount; Decimal)
        {
            Caption = 'Amount';
            AutoFormatType = 1;
        }
        field(12; "Loan No."; Code[20])
        {
            Caption = 'Loan No.';
        }
        field(13; "Transaction Type"; Enum "LoanTransactionType")
        {
            Caption = 'Transaction Type';
        }
        field(14; "Entry Type"; Text[50])
        {
            Caption = 'Entry Type';
        }
        field(15; "Original Created By"; Code[50])
        {
            Caption = 'Original Posted By';
            DataClassification = EndUserIdentifiableInformation;
        }
    }

    keys
    {
        key(PK; "Entry No.")
        {
            Clustered = true;
        }
        key(Document; "Document No.", "Posting Date")
        {
        }
    }
}
