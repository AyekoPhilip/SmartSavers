page 50877 "Smart Cash Deleted Entries"
{
    Caption = 'Smart Cash Deleted Entries';
    PageType = List;
    SourceTable = "Smart Cash Deleted Entry";
    SourceTableView = sorting("Entry No.") order(descending);
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    UsageCategory = History;
    ApplicationArea = All;

    layout
    {
        area(content)
        {
            repeater(Entries)
            {
                field("Deleted At"; Rec."Deleted At")
                {
                    ApplicationArea = All;
                }
                field("Deleted By"; Rec."Deleted By")
                {
                    ApplicationArea = All;
                }
                field("Source Table"; Rec."Source Table")
                {
                    ApplicationArea = All;
                }
                field("Original Entry No."; Rec."Original Entry No.")
                {
                    ApplicationArea = All;
                }
                field("Transaction No."; Rec."Transaction No.")
                {
                    ApplicationArea = All;
                }
                field("Posting Date"; Rec."Posting Date")
                {
                    ApplicationArea = All;
                }
                field("Document No."; Rec."Document No.")
                {
                    ApplicationArea = All;
                }
                field("Account No."; Rec."Account No.")
                {
                    ApplicationArea = All;
                }
                field(Description; Rec.Description)
                {
                    ApplicationArea = All;
                }
                field("Entry Type"; Rec."Entry Type")
                {
                    ApplicationArea = All;
                }
                field(Amount; Rec.Amount)
                {
                    ApplicationArea = All;
                }
                field("Loan No."; Rec."Loan No.")
                {
                    ApplicationArea = All;
                }
                field("Transaction Type"; Rec."Transaction Type")
                {
                    ApplicationArea = All;
                }
                field("Original Created By"; Rec."Original Created By")
                {
                    ApplicationArea = All;
                }
            }
        }
    }
}
